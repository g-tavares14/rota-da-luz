import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_da_luz/modelos/perfil.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/credenciais.dart';
import 'package:rota_da_luz/sessao/sessao.dart';

/// Cofre que falha como o Keychain ou o Keystore quando não abrem.
class _CofreQuebrado implements Cofre {
  @override
  Future<String?> ler(String chave) async =>
      throw PlatformException(code: 'erro');

  @override
  Future<void> gravar(String chave, String valor) async =>
      throw PlatformException(code: 'erro');

  @override
  Future<void> apagar(String chave) async =>
      throw PlatformException(code: 'erro');
}

void main() {
  final credenciais = Credenciais(
    tokenDeAcesso: 'rdl_at_acesso',
    acessoVenceEm: DateTime.utc(2027, 3, 10, 10, 1),
    tokenDeRenovacao: 'rdl_rt_renovacao',
    renovacaoVenceEm: DateTime.utc(2027, 6, 8, 9, 1),
    contaId: '5f1c',
    cadastroCompleto: false,
  );

  group('Credenciais', () {
    test('lê a resposta da API', () {
      final lidas = Credenciais.ler({
        'access_token': 'rdl_at_acesso',
        'access_expires_at': '2027-03-10T10:01:00Z',
        'refresh_token': 'rdl_rt_renovacao',
        'refresh_expires_at': '2027-06-08T09:01:00Z',
        'account': {'id': '5f1c', 'profile_complete': true},
      });

      expect(lidas?.tokenDeAcesso, 'rdl_at_acesso');
      expect(lidas?.acessoVenceEm, DateTime.utc(2027, 3, 10, 10, 1));
      expect(lidas?.tokenDeRenovacao, 'rdl_rt_renovacao');
      expect(lidas?.renovacaoVenceEm, DateTime.utc(2027, 6, 8, 9, 1));
      expect(lidas?.contaId, '5f1c');
      expect(lidas?.cadastroCompleto, isTrue);
    });

    test('resposta incompleta não vira credenciais', () {
      final completa = <String, Object?>{
        'access_token': 'rdl_at_acesso',
        'access_expires_at': '2027-03-10T10:01:00Z',
        'refresh_token': 'rdl_rt_renovacao',
        'refresh_expires_at': '2027-06-08T09:01:00Z',
        'account': {'id': '5f1c', 'profile_complete': true},
      };
      for (final campo in completa.keys) {
        expect(
          Credenciais.ler({...completa}..remove(campo)),
          isNull,
          reason: 'sem $campo',
        );
      }
      expect(
        Credenciais.ler({...completa, 'access_expires_at': 'amanhã'}),
        isNull,
      );
      expect(
        Credenciais.ler({
          ...completa,
          'account': {'id': '5f1c'},
        }),
        isNull,
      );
    });

    test('o texto guardado volta igual', () {
      final voltou = Credenciais.lerGuardadas(credenciais.paraGuardar());

      expect(voltou?.tokenDeAcesso, credenciais.tokenDeAcesso);
      expect(voltou?.acessoVenceEm, credenciais.acessoVenceEm);
      expect(voltou?.tokenDeRenovacao, credenciais.tokenDeRenovacao);
      expect(voltou?.renovacaoVenceEm, credenciais.renovacaoVenceEm);
      expect(voltou?.contaId, credenciais.contaId);
      expect(voltou?.cadastroCompleto, credenciais.cadastroCompleto);
    });

    test('texto estragado não vira credenciais', () {
      expect(Credenciais.lerGuardadas('{'), isNull);
      expect(Credenciais.lerGuardadas('[]'), isNull);
    });

    test('o texto para o log não mostra os tokens', () {
      expect(credenciais.toString(), isNot(contains('rdl_')));
    });
  });

  group('Sessao', () {
    test('começa fechada sem nada guardado', () async {
      final sessao = await Sessao.carregar(CofreNaMemoria());

      expect(sessao.aberta, isFalse);
      expect(sessao.credenciais, isNull);
      expect(sessao.cadastroCompleto, isFalse);
    });

    test('abre com o que ficou guardado', () async {
      final sessao = await Sessao.carregar(
        CofreNaMemoria({Sessao.chaveNoCofre: credenciais.paraGuardar()}),
      );

      expect(sessao.aberta, isTrue);
      expect(sessao.credenciais?.tokenDeRenovacao, 'rdl_rt_renovacao');
    });

    test('começa fechada se o guardado estragou ou o cofre não abre', () async {
      final estragado = await Sessao.carregar(
        CofreNaMemoria({Sessao.chaveNoCofre: 'não é JSON'}),
      );
      expect(estragado.aberta, isFalse);

      final quebrado = await Sessao.carregar(_CofreQuebrado());
      expect(quebrado.aberta, isFalse);
    });

    test('abrir grava no cofre e avisa quem ouve', () async {
      final cofre = CofreNaMemoria();
      final sessao = Sessao(cofre: cofre);
      var avisos = 0;
      sessao.addListener(() {
        avisos++;
        // Quando o aviso chega, o par já está no cofre.
        expect(cofre.valores[Sessao.chaveNoCofre], isNotNull);
      });

      await sessao.abrir(credenciais);

      expect(avisos, 1);
      expect(sessao.aberta, isTrue);
      expect(
        Credenciais.lerGuardadas(cofre.valores[Sessao.chaveNoCofre]!)
            ?.tokenDeAcesso,
        'rdl_at_acesso',
      );
    });

    test('terminar pela API apaga o cofre e marca o motivo', () async {
      final cofre = CofreNaMemoria();
      final sessao = Sessao(cofre: cofre);
      await sessao.abrir(credenciais);
      var avisos = 0;
      sessao.addListener(() => avisos++);

      await sessao.terminarPelaApi();

      expect(avisos, 1);
      expect(sessao.aberta, isFalse);
      expect(sessao.terminouPelaApi, isTrue);
      expect(cofre.valores, isEmpty);

      // Entrar de novo tira a marca.
      await sessao.abrir(credenciais);
      expect(sessao.terminouPelaApi, isFalse);
    });

    group('cópia do perfil', () {
      const perfil = Perfil(
        contaId: '5f1c',
        nomeCompleto: 'Ana Paula Ribeiro',
        cpfMascarado: '•••.982.247-••',
        contatoNome: 'Marcos (irmão)',
        contatoCelular: '+5512998765432',
        modo: ModoDeViagem.aPe,
      );

      test('guardar marca o cadastro como feito e volta ao reabrir', () async {
        final cofre = CofreNaMemoria();
        final sessao = Sessao(cofre: cofre);
        await sessao.abrir(credenciais);

        await sessao.guardarPerfil(perfil);

        expect(sessao.cadastroCompleto, isTrue);
        final reaberta = await Sessao.carregar(cofre);
        expect(reaberta.cadastroCompleto, isTrue);
        expect(reaberta.perfil?.nomeCompleto, 'Ana Paula Ribeiro');
        expect(reaberta.perfil?.cpfMascarado, '•••.982.247-••');
      });

      test(
        'cópia antiga com o CPF inteiro é gravada de novo sem ele',
        () async {
          final cofre = CofreNaMemoria({
            Sessao.chaveNoCofre: credenciais.paraGuardar(),
            Sessao.chaveDoPerfil: jsonEncode({
              'account': {'id': '5f1c'},
              'profile': {
                'full_name': 'Ana Paula Ribeiro',
                'cpf': '52998224725',
                'cpf_masked': '•••.982.247-••',
                'emergency_contact': {
                  'name': 'Marcos (irmão)',
                  'phone': '+5512998765432',
                },
                'travel_mode': 'walk',
              },
            }),
          });

          final sessao = await Sessao.carregar(cofre);

          expect(sessao.perfil?.nomeCompleto, 'Ana Paula Ribeiro');
          expect(cofre.valores[Sessao.chaveDoPerfil], perfil.paraGuardar());
          expect(cofre.valores[Sessao.chaveDoPerfil], isNot(contains('52998')));
        },
      );

      test(
        'fica quando a API termina a sessão (o SOS usa o contato)',
        () async {
          final cofre = CofreNaMemoria();
          final sessao = Sessao(cofre: cofre);
          await sessao.abrir(credenciais);
          await sessao.guardarPerfil(perfil);

          await sessao.terminarPelaApi();

          expect(sessao.perfil?.contatoNome, 'Marcos (irmão)');
          expect(cofre.valores.keys, [Sessao.chaveDoPerfil]);
        },
      );

      test('a mesma conta entrando de novo mantém a cópia', () async {
        final cofre = CofreNaMemoria();
        final sessao = Sessao(cofre: cofre);
        await sessao.abrir(credenciais);
        await sessao.guardarPerfil(perfil);
        await sessao.terminarPelaApi();

        await sessao.abrir(credenciais);

        expect(sessao.perfil, isNotNull);
      });

      test('outra conta entrando apaga a cópia da anterior', () async {
        final cofre = CofreNaMemoria();
        final sessao = Sessao(cofre: cofre);
        await sessao.abrir(credenciais);
        await sessao.guardarPerfil(perfil);
        await sessao.terminarPelaApi();

        await sessao.abrir(
          Credenciais(
            tokenDeAcesso: 'rdl_at_outra',
            acessoVenceEm: credenciais.acessoVenceEm,
            tokenDeRenovacao: 'rdl_rt_outra',
            renovacaoVenceEm: credenciais.renovacaoVenceEm,
            contaId: '9a9a',
            cadastroCompleto: true,
          ),
        );

        expect(sessao.perfil, isNull);
        expect(cofre.valores.containsKey(Sessao.chaveDoPerfil), isFalse);
      });

      test('sair apaga os tokens e a cópia', () async {
        final cofre = CofreNaMemoria();
        final sessao = Sessao(cofre: cofre);
        await sessao.abrir(credenciais);
        await sessao.guardarPerfil(perfil);

        await sessao.sair();

        expect(sessao.aberta, isFalse);
        expect(sessao.perfil, isNull);
        expect(sessao.terminouPelaApi, isFalse);
        expect(cofre.valores, isEmpty);
      });

      test('o texto para o log não mostra dados da pessoa', () {
        expect(perfil.toString(), isNot(contains('Ana')));
        expect(perfil.toString(), isNot(contains('529')));
        expect(perfil.toString(), isNot(contains('+55')));
      });
    });

    test('sem cofre, a sessão abre só na memória', () async {
      final sessao = Sessao(cofre: _CofreQuebrado());

      await sessao.abrir(credenciais);

      expect(sessao.aberta, isTrue);
    });
  });

  group('CofreSeguro', () {
    test('lê, grava e apaga pelo flutter_secure_storage', () async {
      FlutterSecureStorage.setMockInitialValues({'sessao': 'antigo'});
      final cofre = CofreSeguro();

      expect(await cofre.ler('sessao'), 'antigo');
      await cofre.gravar('sessao', 'novo');
      expect(await cofre.ler('sessao'), 'novo');
      await cofre.apagar('sessao');
      expect(await cofre.ler('sessao'), isNull);
    });
  });
}
