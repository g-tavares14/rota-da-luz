import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import 'pacote.dart';

class BancoDoPacote extends GeneratedDatabase {
  BancoDoPacote(File arquivo)
    : super(NativeDatabase.createInBackground(arquivo));
  BancoDoPacote.naMemoria() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) => customStatement('''
      CREATE TABLE pacote (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        etag TEXT NOT NULL,
        conteudo TEXT NOT NULL
      )
    '''),
  );

  Future<Pacote?> ler() async {
    final linha = await customSelect('SELECT etag, conteudo FROM pacote')
        .getSingleOrNull();
    return linha == null
        ? null
        : Pacote.ler(
            linha.read<String>('conteudo'),
            linha.read<String>('etag'),
          );
  }

  Future<void> salvar(Pacote pacote) => transaction(
    () => customStatement('INSERT OR REPLACE INTO pacote VALUES (1, ?, ?)', [
      pacote.etag,
      jsonEncode(pacote.dados),
    ]),
  );
}
