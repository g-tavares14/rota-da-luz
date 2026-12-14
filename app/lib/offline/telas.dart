import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../avisos/secao_de_avisos.dart';
import '../componentes/numeros_de_emergencia.dart';
import '../navegacao/rotas.dart';
import '../posicao/controle_da_posicao.dart';
import '../sos/tela_pedir_ajuda.dart';
import '../telas/sos/conteudo_primeiros_socorros.dart';
import '../telas/sos/tela_primeiros_socorros.dart';
import '../tema/tema.dart';
import 'caminhada.dart';
import 'mapa.dart';
import 'pacote.dart';

String _km(num metros) =>
    '${(metros / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

class TelaOffline extends StatelessWidget {
  const TelaOffline(this.app, this.rota, {super.key, this.numero});
  final Caminhada app;
  final String rota;
  final int? numero;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => _pagina(context),
  );

  Widget _pagina(BuildContext context) {
    final p = app.pacote;
    final mapa = app.download?.mapaDisponivel;
    final progresso = app.progresso;
    final metros = progresso?.metros;
    final tema = Theme.of(context).textTheme;
    final cores = PaletaRota.of(context);
    final avisos = <Widget>[
      if (p?.provisoria == true)
        const Text(
          'Rota provisória · Traçado aproximado e apoios fictícios.\n© colaboradores do OpenStreetMap',
        ),
      if (progresso?.desvio == true)
        Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cores.fundoAlerta,
              border: Border.all(color: cores.alerta, width: 3),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber, color: cores.textoSobreAlerta),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Fora da rota · ${_km(progresso!.posicao!.distanciaDaRota)} do caminho',
                    style: tema.titleLarge?.copyWith(
                      color: cores.textoSobreAlerta,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
    if (rota == Rotas.primeirosSocorros) {
      return TelaPrimeirosSocorros(
        assuntos:
            p
                ?.lista('first_aid')
                .map(
                  (item) => AssuntoDeSocorro(
                    titulo: item['title']! as String,
                    icone: switch (item['icon']) {
                      'sun' => Icons.wb_sunny_outlined,
                      'walk' => Icons.directions_walk,
                      'bite' => Icons.pest_control,
                      'bandage' => Icons.healing,
                      _ => Icons.warning_amber,
                    },
                    passos: List<String>.from(item['steps']! as List<Object?>),
                    quandoPedirAjuda: item['when_to_get_help']! as String,
                    ligarPara: ServicoDeEmergencia.values
                        .where((s) => s.numero == item['call'])
                        .firstOrNull,
                  ),
                )
                .toList() ??
            assuntosDeSocorro,
      );
    }
    if (rota == Rotas.sos) return TelaPedirAjuda(app.sos);
    if (rota == Rotas.permissoes) {
      return _lista(context, 'Localização', [
        const Text(
          'Use a localização durante a caminhada para ver sua posição e receber avisos de desvio. Você pode continuar sem permitir.',
        ),
        Text(app.situacao),
        _gps(),
        FilledButton(
          onPressed: () => context.push(Rotas.pacote),
          child: const Text('Continuar'),
        ),
      ]);
    }
    if (rota == Rotas.pacote || p == null || progresso == null) {
      return _lista(context, 'Pacote offline', [
        if (p == null)
          const Text(
            'Baixe a rota antes de caminhar. Prefira uma conexão Wi-Fi.',
          ),
        if (p != null) ...[
          Text(
            'Versão ${p.versao} · ${p.etapas.length} etapas salvas',
            style: tema.titleLarge,
          ),
          if (mapa != null)
            Text('Mapa salvo · ${(mapa.tamanho / 1e6).toStringAsFixed(1)} MB')
          else if (!app.ocupado || p.mapa == null)
            const Text('Mapa de fundo indisponível. O traçado está salvo.'),
          ...avisos,
        ],
        if (app.ocupado) ...[
          LinearProgressIndicator(value: app.fracao),
          Text(
            app.fracao == null
                ? 'Verificando pacote…'
                : 'Mapa · ${(app.fracao! * 100).floor()}% de ${(app.total / 1e6).toStringAsFixed(1)} MB',
          ),
        ],
        if (app.erro != null) Text(app.erro!),
        if (!app.ocupado)
          FilledButton(
            onPressed: app.atualizar,
            child: Text(
              app.erro != null
                  ? 'Tentar novamente'
                  : p == null
                  ? 'Baixar pacote'
                  : 'Verificar atualização',
            ),
          ),
        if (p != null)
          OutlinedButton(
            onPressed: () => context.go(Rotas.caminho),
            child: const Text('Continuar'),
          ),
        if (rota != Rotas.pacote)
          _link(context, 'Configurar localização', Rotas.permissoes),
        _link(context, 'Primeiros socorros', Rotas.primeirosSocorros),
      ]);
    }
    if (rota == Rotas.mapa) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              ...avisos,
              Expanded(
                child: MapaOffline(key: ValueKey((p, mapa?.hash)), app: app),
              ),
            ],
          ),
        ),
      );
    }
    final publicacoes = app.avisos;
    if (rota == Rotas.avisos) {
      return _lista(context, 'Avisos', [
        ...avisos,
        if (publicacoes != null)
          SecaoDeAvisos(publicacoes, p, todas: true)
        else
          const Text('Não foi possível consultar os avisos.'),
      ]);
    }
    final etapa = p.etapas.where((e) => e.numero == numero).firstOrNull;
    if (rota == Rotas.etapas && etapa == null) {
      return _lista(context, 'Etapas', [
        ...avisos,
        Text(
          '${p.etapas.length} etapas · ${_km(p.comprimento)}',
          style: tema.titleLarge,
        ),
        for (final e in p.etapas)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${e.numero}. ${e.origem} → ${e.destino}'),
            subtitle: Text('${_km(e.fim - e.inicio)} · subida ${e.subida} m'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(Rotas.etapa(e.numero)),
          ),
      ]);
    }
    if (etapa != null) {
      return _lista(context, 'Etapa ${etapa.numero}', [
        ...avisos,
        Text('${etapa.origem} → ${etapa.destino}', style: tema.headlineSmall),
        Text(
          '${_km(etapa.fim - etapa.inicio)} · subida acumulada ${etapa.subida} m\nAltitude de ${etapa.minima} a ${etapa.maxima} m',
        ),
        if (etapa.nota != null) Text(etapa.nota!),
        if (publicacoes != null)
          SecaoDeAvisos(publicacoes, p, numero: etapa.numero),
        Text('Pontos e apoios', style: tema.titleLarge),
        for (final ponto in p.locais.where(
          (l) => l.metro >= etapa.inicio && l.metro <= etapa.fim,
        ))
          _local(ponto, etapa.inicio),
      ]);
    }
    final atual = metros == null
        ? null
        : p.etapas.where((e) => e.fim > metros).firstOrNull ?? p.etapas.last;
    final proximos = p.locais.where((l) => l.metro >= (metros ?? 0)).take(5);
    return _lista(context, 'Caminho', [
      ...avisos,
      if (atual != null && metros != null) ...[
        Text(
          'Etapa ${atual.numero} de ${p.etapas.length}',
          style: tema.titleMedium,
        ),
        Text('${atual.origem} → ${atual.destino}', style: tema.headlineSmall),
        LinearProgressIndicator(
          value: (metros / p.comprimento).clamp(0, 1),
          minHeight: 12,
        ),
        Text(
          '${_km(metros)} na rota · faltam ${_km(p.comprimento - metros)}',
          style: tema.titleMedium,
        ),
      ],
      Text(app.situacao),
      if (publicacoes != null)
        SecaoDeAvisos(publicacoes, p, numero: atual?.numero),
      if (metros == null || app.situacao != 'GPS ativo') _gps(),
      if (!p.provisoria && app.sessao.cadastroCompleto)
        ControleDaPosicao(app.posicao, app.verificacao),
      FilledButton(
        onPressed: () => context.go(Rotas.mapa),
        child: const Text('Ver mapa'),
      ),
      OutlinedButton(
        onPressed: () => context.go(Rotas.etapas),
        child: const Text('Todas as etapas'),
      ),
      Text(
        metros == null ? 'Do início da rota' : 'Próximos pontos',
        style: tema.titleLarge,
      ),
      for (final ponto in proximos) _local(ponto, metros ?? 0),
      _link(context, 'Primeiros socorros', Rotas.primeirosSocorros),
      _link(context, 'Pacote offline · versão ${p.versao}', Rotas.pacote),
    ]);
  }

  Widget _gps() => OutlinedButton(
    onPressed: app.configurarGps,
    child: Text(
      app.ajustes || app.servicoDesligado
          ? 'Abrir ajustes'
          : 'Usar localização',
    ),
  );

  Widget _local(LocalDaRota local, num referencia) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(local.carimbo ? Icons.approval : Icons.place_outlined),
    title: Text(local.nome),
    subtitle: Text(
      [
        _km(local.metro - referencia),
        if (local.provisorio)
          local.carimbo ? 'Ponto de teste' : 'Apoio fictício',
        if (local.descricao != null) local.descricao!,
      ].join(' · '),
    ),
  );

  Widget _link(BuildContext context, String texto, String destino) =>
      OutlinedButton(
        onPressed: () => context.push(destino),
        child: Text(texto),
      );

  Widget _lista(BuildContext context, String titulo, List<Widget> filhos) =>
      Scaffold(
        appBar: AppBar(
          title: Text(titulo),
          actions: [
            if (rota != Rotas.sos &&
                rota != Rotas.caminho &&
                rota != Rotas.etapas &&
                rota != Rotas.avisos)
              TextButton(
                onPressed: () => context.push(Rotas.sos),
                child: const Text('SOS'),
              ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              for (final filho in filhos)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: filho,
                ),
            ],
          ),
        ),
      );
}
