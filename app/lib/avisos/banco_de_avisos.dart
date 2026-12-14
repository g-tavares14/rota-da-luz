import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import 'publicacoes.dart';

/// Arquivo independente: uma falha aqui não impede a abertura do pacote.
class BancoDeAvisos extends GeneratedDatabase {
  BancoDeAvisos(File arquivo)
    : super(NativeDatabase.createInBackground(arquivo));
  BancoDeAvisos.naMemoria() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) => customStatement('''
      CREATE TABLE avisos (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        consulta TEXT NOT NULL,
        conteudo TEXT NOT NULL
      )
    '''),
  );

  Future<Publicacoes?> ler() async {
    final linha = await customSelect('SELECT consulta, conteudo FROM avisos')
        .getSingleOrNull();
    return linha == null
        ? null
        : Publicacoes.ler(
            jsonDecode(linha.read<String>('conteudo')),
            DateTime.parse(linha.read<String>('consulta')),
          );
  }

  Future<Publicacoes> salvar(Object? dados, DateTime consulta) async {
    final copia = Publicacoes.ler(dados, consulta);
    // O JSON validado inclui a versão da rota e as identidades das etapas.
    final texto = jsonEncode(dados);
    await transaction(
      () => customStatement('INSERT OR REPLACE INTO avisos VALUES (1, ?, ?)', [
        consulta.toUtc().toIso8601String(),
        texto,
      ]),
    );
    return copia;
  }
}
