import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/fila/banco_da_fila.dart';
import 'package:rota_da_luz/fila/item_da_fila.dart';
import 'package:sqlite3/sqlite3.dart';

final inicio = DateTime.utc(2027, 3, 10, 9);

void main() {
  group('BancoDaFila', () {
    late BancoDaFila banco;

    setUp(() {
      banco = BancoDaFila.naMemoria();
      addTearDown(banco.fechar);
    });

    ItemDaFila item(
      String id,
      TipoDeItem tipo, {
      String conta = 'conta-a',
      Duration depois = Duration.zero,
    }) => ItemDaFila(
      id: id,
      contaId: conta,
      tipo: tipo,
      dados: {'n': id},
      registradoEm: inicio.add(depois),
    );

    test('não persiste posições; carimbos mais novos primeiro', () {
      banco
        ..guardar(item('p1', TipoDeItem.posicao))
        ..guardar(
          item('p2', TipoDeItem.posicao, depois: const Duration(minutes: 5)),
        )
        ..guardar(item('c1', TipoDeItem.carimbo))
        ..guardar(
          item('c2', TipoDeItem.carimbo, depois: const Duration(hours: 1)),
        );

      final prontos = banco.prontos(
        contaId: 'conta-a',
        agora: inicio,
        limite: 10,
      );

      expect(prontos.map((i) => i.id), ['c2', 'c1']);
      expect(banco.contar(), 2);
      expect(prontos.first.dados, {'n': 'c2'});
      expect(prontos.first.registradoEm, inicio.add(const Duration(hours: 1)));
    });

    test('só os carimbos da conta, até o limite', () {
      banco
        ..guardar(item('a1', TipoDeItem.carimbo))
        ..guardar(item('a2', TipoDeItem.carimbo))
        ..guardar(item('a3', TipoDeItem.carimbo))
        ..guardar(item('b1', TipoDeItem.carimbo, conta: 'conta-b'));

      expect(
        banco
            .prontos(contaId: 'conta-a', agora: inicio, limite: 2)
            .map((i) => i.id),
        ['a1', anyOf('a2', 'a3')],
      );
      expect(
        banco
            .prontos(contaId: 'conta-a', agora: inicio, limite: 1)
            .map((i) => i.id),
        ['a1'],
      );
    });

    test('um id repetido não entra duas vezes', () {
      banco
        ..guardar(item('a1', TipoDeItem.carimbo))
        ..guardar(item('a1', TipoDeItem.carimbo));

      expect(banco.contar(), 1);
    });

    test('adiado só fica pronto depois do instante e conta a tentativa', () {
      banco
        ..guardar(item('a1', TipoDeItem.carimbo))
        ..adiar(['a1'], inicio.add(const Duration(seconds: 30)));

      expect(
        banco.prontos(contaId: 'conta-a', agora: inicio, limite: 10),
        isEmpty,
      );
      final depois = banco.prontos(
        contaId: 'conta-a',
        agora: inicio.add(const Duration(seconds: 30)),
        limite: 10,
      );
      expect(depois.single.tentativas, 1);
    });

    test('recusado fica guardado com o erro e não sai mais', () {
      banco
        ..guardar(item('a1', TipoDeItem.carimbo))
        ..recusar('a1', 'invalid_item');

      expect(
        banco.prontos(contaId: 'conta-a', agora: inicio, limite: 10),
        isEmpty,
      );
      expect(banco.contar(estado: 'rejected'), 1);
      expect(banco.erroDe('a1'), 'invalid_item');
    });

    test('apaga os enviados e os antigos', () {
      banco
        ..guardar(item('a1', TipoDeItem.carimbo))
        ..guardar(
          item('a2', TipoDeItem.carimbo, depois: const Duration(days: 31)),
        )
        ..guardar(
          item('a3', TipoDeItem.carimbo, depois: const Duration(days: 31)),
        )
        ..apagar(['a3']);

      expect(banco.apagarAntigos(inicio.add(const Duration(days: 1))), 1);
      expect(
        banco
            .prontos(
              contaId: 'conta-a',
              agora: inicio.add(const Duration(days: 40)),
              limite: 10,
            )
            .map((i) => i.id),
        ['a2'],
      );
    });

    test(
      'ao reabrir elimina só posições antigas e preserva passaporte e fila',
      () {
        final pasta = Directory.systemTemp.createTempSync('fila-antiga');
        addTearDown(() => pasta.deleteSync(recursive: true));
        final caminho = '${pasta.path}/fila.db';
        BancoDaFila.abrir(caminho)
          ..carimbar('conta-a', {'point': 'a', 'method': 'gps'}, inicio)
          ..guardar(item('c2', TipoDeItem.carimbo, conta: 'conta-b'))
          ..recusar('c2', 'invalid_item')
          ..fechar();
        void inserirLegado() {
          final antigo = sqlite3.open(caminho);
          antigo.execute('''
          INSERT INTO outbox(id,account_id,type,priority,data,recorded_at,state) VALUES
          ('p1','conta-a','position',1,'{}',0,'pending'),
          ('p2','conta-b','position',2,'{}',0,'rejected')
        ''');
          antigo.close();
        }

        inserirLegado();
        final reaberto = BancoDaFila.abrir(caminho);
        addTearDown(reaberto.fechar);
        expect(reaberto.contar(), 1);
        expect(reaberto.contar(estado: 'rejected'), 1);
        expect(reaberto.erroDe('c2'), 'invalid_item');
        expect(reaberto.passaporte('conta-a').values.single.estado, 'pending');
        // Mesmo uma gravação de outra conexão após a abertura não pode
        // transformar uma posição em carimbo usando a prioridade 1.
        inserirLegado();
        final lote = reaberto.prontos(
          contaId: 'conta-a',
          agora: inicio,
          limite: 10,
        );
        expect(lote.single.tipo, TipoDeItem.carimbo);
        expect(lote.single.dados['point'], 'a');
      },
    );

    test('guarda num arquivo e lê de novo ao abrir', () {
      final pasta = Directory.systemTemp.createTempSync('fila');
      addTearDown(() => pasta.deleteSync(recursive: true));
      final caminho = '${pasta.path}/fila.db';
      BancoDaFila.abrir(caminho)
        ..guardar(item('a1', TipoDeItem.carimbo))
        ..fechar();

      final reaberto = BancoDaFila.abrir(caminho);
      addTearDown(reaberto.fechar);

      expect(reaberto.contar(), 1);
    });
  });
}
