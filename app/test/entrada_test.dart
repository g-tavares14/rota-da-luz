import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/componentes/opcao_em_cartao.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/telas/entrada/tela_cadastro.dart';
import 'package:rota_da_luz/telas/entrada/tela_codigo.dart';
import 'package:rota_da_luz/telas/entrada/tela_permissoes.dart';

void main() {
  Future<void> abrir(WidgetTester tester, String rota) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RotaDaLuzApp(localInicial: rota));
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder alvo) async {
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  group('Entrar', () {
    testWidgets('mostra o celular, o aviso de internet e os termos', (
      tester,
    ) async {
      await abrir(tester, Rotas.entrar);

      expect(find.text('Entre com seu celular'), findsOneWidget);
      expect(find.text('+55'), findsOneWidget);
      expect(find.text('Receber código por SMS'), findsOneWidget);
      expect(
        find.textContaining('Só este passo precisa de internet'),
        findsOneWidget,
      );
      expect(find.textContaining('Termos de uso'), findsOneWidget);
    });

    testWidgets('pede o número antes de mandar o código', (tester) async {
      await abrir(tester, Rotas.entrar);

      await tocar(tester, find.text('Receber código por SMS'));
      expect(
        find.text('Digite o número do seu celular com o DDD.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '129',
      );
      await tocar(tester, find.text('Receber código por SMS'));
      expect(
        find.text('Confira o número: o DDD e mais 9 números, começando com 9.'),
        findsOneWidget,
      );
    });

    testWidgets('formata o número e segue para o código', (tester) async {
      await abrir(tester, Rotas.entrar);

      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '12991234567',
      );
      await tester.pump();
      expect(find.text('(12) 99123-4567'), findsOneWidget);

      await tocar(tester, find.text('Receber código por SMS'));
      expect(find.byType(TelaCodigo), findsOneWidget);
    });

    testWidgets('troca para e-mail e volta para celular', (tester) async {
      await abrir(tester, Rotas.entrar);

      await tocar(tester, find.text('Prefiro usar e-mail'));
      expect(find.text('Entre com seu e-mail'), findsOneWidget);
      expect(find.text('Receber código por e-mail'), findsOneWidget);
      expect(find.byKey(const ValueKey('campo-celular')), findsNothing);

      await tester.enterText(find.byKey(const ValueKey('campo-email')), 'ana@');
      await tocar(tester, find.text('Receber código por e-mail'));
      expect(
        find.text('Confira o e-mail, ex.: nome@email.com'),
        findsOneWidget,
      );

      await tocar(tester, find.text('Prefiro usar celular'));
      expect(find.text('Entre com seu celular'), findsOneWidget);
    });
  });

  group('Cadastro', () {
    testWidgets('mostra o passo 1 de 3 e os campos do design', (tester) async {
      await abrir(tester, Rotas.cadastro);

      expect(find.text('PASSO 1 DE 3'), findsOneWidget);
      expect(find.text('Seus dados'), findsOneWidget);
      for (final rotulo in [
        'Nome completo',
        'CPF ou passaporte',
        'Contato de emergência',
        'Como você vai fazer a rota?',
      ]) {
        expect(find.text(rotulo), findsOneWidget, reason: rotulo);
      }
    });

    testWidgets('aponta o que falta preencher', (tester) async {
      await abrir(tester, Rotas.cadastro);

      await tocar(tester, find.text('Continuar'));
      await tester.dragUntilVisible(
        find.text('Escreva o nome completo, como vai sair no certificado.'),
        find.byType(SingleChildScrollView),
        const Offset(0, 200),
      );
      expect(
        find.text('Escreva o nome completo, como vai sair no certificado.'),
        findsOneWidget,
      );
      expect(
        find.text('Digite o seu CPF ou o número do passaporte.'),
        findsOneWidget,
      );
      expect(find.byType(TelaCadastro), findsOneWidget);
    });

    testWidgets('escolhe de bike no lugar de a pé', (tester) async {
      await abrir(tester, Rotas.cadastro);

      OpcaoEmCartao opcao(String chave) =>
          tester.widget<OpcaoEmCartao>(find.byKey(ValueKey(chave)));
      expect(opcao('opcao-a-pe').selecionada, isTrue);
      expect(opcao('opcao-de-bike').selecionada, isFalse);

      await tocar(tester, find.byKey(const ValueKey('opcao-de-bike')));
      expect(opcao('opcao-a-pe').selecionada, isFalse);
      expect(opcao('opcao-de-bike').selecionada, isTrue);
    });

    testWidgets('com tudo preenchido segue para as permissões', (tester) async {
      await abrir(tester, Rotas.cadastro);

      final campos = {
        'campo-nome': 'Ana Paula Ribeiro',
        'campo-documento': '12345678909',
        'campo-contato-nome': 'Marcos Ribeiro (irmão)',
        'campo-contato-telefone': '12998765432',
      };
      for (final MapEntry(key: chave, value: texto) in campos.entries) {
        final campo = find.byKey(ValueKey(chave));
        await tester.ensureVisible(campo);
        await tester.enterText(campo, texto);
      }
      await tester.pump();
      expect(find.text('123.456.789-09'), findsOneWidget);

      await tocar(tester, find.text('Continuar'));
      expect(find.byType(TelaPermissoes), findsOneWidget);
    });
  });
}
