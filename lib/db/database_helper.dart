import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';
import '../models/pessoa.dart';
import '../models/conta.dart';
import '../models/divida.dart';

class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    sqfliteFfiInit();
    final factory = databaseFactoryFfi;
    final dir = Directory(p.join(
      Platform.environment['APPDATA'] ?? Directory.systemTemp.path,
      'devedores_safados',
    ));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final path = p.join(dir.path, 'app.db');
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE pessoas (
        id TEXT PRIMARY KEY,
        nome TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE contas (
        id TEXT PRIMARY KEY,
        descricao TEXT NOT NULL,
        valor_total REAL NOT NULL,
        data TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE dividas (
        id TEXT PRIMARY KEY,
        conta_id TEXT NOT NULL REFERENCES contas(id) ON DELETE CASCADE,
        pessoa_id TEXT NOT NULL REFERENCES pessoas(id) ON DELETE CASCADE,
        valor REAL NOT NULL,
        valor_pago REAL NOT NULL DEFAULT 0,
        pago INTEGER NOT NULL DEFAULT 0,
        data_pagamento TEXT
      )
    ''');
    await db.execute('CREATE INDEX idx_dividas_pessoa ON dividas(pessoa_id)');
    await db.execute('CREATE INDEX idx_dividas_conta ON dividas(conta_id)');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
          'ALTER TABLE dividas ADD COLUMN valor_pago REAL NOT NULL DEFAULT 0');
      // Backfill: linhas com pago=1 viram totalmente pagas.
      await db.execute('UPDATE dividas SET valor_pago = valor WHERE pago = 1');
    }
  }

  Future<List<Pessoa>> listarPessoasComSaldo() async {
    final database = await db;
    final rows = await database.rawQuery('''
      SELECT p.id, p.nome,
        COALESCE((SELECT SUM(d.valor - d.valor_pago) FROM dividas d
                  WHERE d.pessoa_id = p.id AND d.valor_pago < d.valor), 0) AS saldo
      FROM pessoas p
      ORDER BY p.nome COLLATE NOCASE
    ''');
    return rows
        .map((r) => Pessoa.fromMap(r, saldo: (r['saldo'] as num).toDouble()))
        .toList();
  }

  Future<void> inserirPessoa(Pessoa p) async {
    final database = await db;
    await database.insert('pessoas', p.toMap());
  }

  Future<void> deletarPessoa(String id) async {
    final database = await db;
    await database.delete('pessoas', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> atualizarPessoa(String id, String nome) async {
    final database = await db;
    await database.update(
      'pessoas',
      {'nome': nome},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> atualizarContaDescricao(String id, String descricao) async {
    final database = await db;
    await database.update(
      'contas',
      {'descricao': descricao},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Atualiza o valor de uma dívida. Se o novo valor for menor que o
  /// já pago, faz cap em valor_pago = novoValor (quitada).
  Future<void> atualizarValorDivida(String dividaId, double novoValor) async {
    if (novoValor <= 0) return;
    final database = await db;
    await database.transaction((tx) async {
      final rows = await tx.query('dividas',
          columns: ['valor_pago'],
          where: 'id = ?',
          whereArgs: [dividaId]);
      if (rows.isEmpty) return;
      final pago = (rows.first['valor_pago'] as num).toDouble();
      final novoPago = pago > novoValor ? novoValor : pago;
      final quitado = novoPago >= novoValor - 0.001;
      await tx.update(
        'dividas',
        {
          'valor': novoValor,
          'valor_pago': novoPago,
          'pago': quitado ? 1 : 0,
          'data_pagamento': quitado
              ? (pago >= novoValor
                  ? DateTime.now().toIso8601String()
                  : DateTime.now().toIso8601String())
              : null,
        },
        where: 'id = ?',
        whereArgs: [dividaId],
      );
    });
  }

  Future<List<Pessoa>> listarPessoasSimples() async {
    final database = await db;
    final rows = await database.query('pessoas', orderBy: 'nome COLLATE NOCASE');
    return rows.map((r) => Pessoa.fromMap(r)).toList();
  }

  Future<void> lancarConta({
    required Conta conta,
    required Map<String, double> valoresPorPessoa,
  }) async {
    final database = await db;
    await database.transaction((tx) async {
      await tx.insert('contas', conta.toMap());
      for (final entry in valoresPorPessoa.entries) {
        if (entry.value <= 0) continue;
        final divida = Divida(
          id: '${conta.id}_${entry.key}',
          contaId: conta.id,
          pessoaId: entry.key,
          valor: entry.value,
        );
        await tx.insert('dividas', divida.toMap());
      }
    });
  }

  Future<List<Map<String, Object?>>> listarDividasDaPessoa(String pessoaId) async {
    final database = await db;
    return database.rawQuery('''
      SELECT d.id, d.valor, d.valor_pago, d.data_pagamento,
             c.descricao AS conta_descricao, c.data AS conta_data
      FROM dividas d
      JOIN contas c ON c.id = d.conta_id
      WHERE d.pessoa_id = ?
      ORDER BY (d.valor_pago >= d.valor) ASC, c.data DESC
    ''', [pessoaId]);
  }

  Future<List<Map<String, Object?>>> listarContasGeral() async {
    final database = await db;
    return database.rawQuery('''
      SELECT c.id, c.descricao, c.valor_total, c.data,
             COUNT(d.id) AS qtd_dividas,
             COALESCE(SUM(d.valor_pago), 0) AS pago,
             COALESCE(SUM(d.valor - d.valor_pago), 0) AS pendente
      FROM contas c
      LEFT JOIN dividas d ON d.conta_id = c.id
      GROUP BY c.id
      ORDER BY c.data DESC
    ''');
  }

  Future<Map<String, double>> totaisGerais() async {
    final database = await db;
    final r = await database.rawQuery('''
      SELECT
        COALESCE(SUM(valor_pago), 0) AS pago,
        COALESCE(SUM(valor - valor_pago), 0) AS pendente
      FROM dividas
    ''');
    return {
      'pago': (r.first['pago'] as num).toDouble(),
      'pendente': (r.first['pendente'] as num).toDouble(),
    };
  }

  Future<String> exportarCsv() async {
    final database = await db;
    final rows = await database.rawQuery('''
      SELECT c.data AS data, c.descricao AS conta, c.valor_total AS valor_conta,
             p.nome AS pessoa, d.valor AS valor_pessoa, d.valor_pago AS pago,
             d.data_pagamento AS data_pagamento
      FROM dividas d
      JOIN contas c ON c.id = d.conta_id
      JOIN pessoas p ON p.id = d.pessoa_id
      ORDER BY c.data DESC, p.nome
    ''');
    final buf = StringBuffer();
    buf.writeln('data,conta,valor_conta,pessoa,valor_pessoa,valor_pago,restante,data_pagamento');
    String esc(Object? v) {
      if (v == null) return '';
      final s = v.toString().replaceAll('"', '""');
      return s.contains(',') || s.contains('"') ? '"$s"' : s;
    }
    for (final r in rows) {
      final valor = (r['valor_pessoa'] as num).toDouble();
      final pago = (r['pago'] as num).toDouble();
      buf.writeln([
        esc(r['data']),
        esc(r['conta']),
        esc(r['valor_conta']),
        esc(r['pessoa']),
        valor.toStringAsFixed(2),
        pago.toStringAsFixed(2),
        (valor - pago).toStringAsFixed(2),
        esc(r['data_pagamento']),
      ].join(','));
    }
    return buf.toString();
  }

  /// Registra um pagamento adicional. Acumula em valor_pago, limitado ao valor total.
  /// Quando atinge o total, marca pago=1 e grava data_pagamento.
  Future<void> registrarPagamento(String dividaId, double valor) async {
    if (valor <= 0) return;
    final database = await db;
    await database.transaction((tx) async {
      final rows = await tx.query('dividas',
          columns: ['valor', 'valor_pago'],
          where: 'id = ?',
          whereArgs: [dividaId]);
      if (rows.isEmpty) return;
      final total = (rows.first['valor'] as num).toDouble();
      final atual = (rows.first['valor_pago'] as num).toDouble();
      final novo = (atual + valor).clamp(0, total).toDouble();
      final quitado = novo >= total - 0.001;
      await tx.update(
        'dividas',
        {
          'valor_pago': novo,
          'pago': quitado ? 1 : 0,
          'data_pagamento':
              quitado ? DateTime.now().toIso8601String() : null,
        },
        where: 'id = ?',
        whereArgs: [dividaId],
      );
    });
  }

  Future<void> desfazerPagamento(String dividaId) async {
    final database = await db;
    await database.update(
      'dividas',
      {'valor_pago': 0, 'pago': 0, 'data_pagamento': null},
      where: 'id = ?',
      whereArgs: [dividaId],
    );
  }

  Future<void> deletarDivida(String dividaId) async {
    final database = await db;
    await database.delete('dividas', where: 'id = ?', whereArgs: [dividaId]);
  }

  Future<void> deletarDividas(List<String> dividaIds) async {
    if (dividaIds.isEmpty) return;
    final database = await db;
    final placeholders = List.filled(dividaIds.length, '?').join(',');
    await database.delete('dividas',
        where: 'id IN ($placeholders)', whereArgs: dividaIds);
  }

  /// Lança várias dívidas avulsas para uma única pessoa, cada uma em sua
  /// própria conta (descrição + valor), sem envolver rateio com terceiros.
  Future<void> lancarDividasAvulsas({
    required String pessoaId,
    required List<({String descricao, double valor})> itens,
  }) async {
    if (itens.isEmpty) return;
    final database = await db;
    await database.transaction((tx) async {
      for (final item in itens) {
        if (item.valor <= 0 || item.descricao.trim().isEmpty) continue;
        final conta = Conta(
          id: const Uuid().v4(),
          descricao: item.descricao.trim(),
          valorTotal: item.valor,
          data: DateTime.now(),
        );
        await tx.insert('contas', conta.toMap());
        final divida = Divida(
          id: '${conta.id}_$pessoaId',
          contaId: conta.id,
          pessoaId: pessoaId,
          valor: item.valor,
        );
        await tx.insert('dividas', divida.toMap());
      }
    });
  }

  /// Marca a dívida como totalmente paga (atalho).
  Future<void> quitarDivida(String dividaId) async {
    final database = await db;
    await database.rawUpdate('''
      UPDATE dividas
      SET valor_pago = valor, pago = 1, data_pagamento = ?
      WHERE id = ?
    ''', [DateTime.now().toIso8601String(), dividaId]);
  }

  /// Marca todas as dívidas em aberto de uma pessoa como totalmente pagas.
  Future<void> quitarTodasDividasDaPessoa(String pessoaId) async {
    final database = await db;
    await database.rawUpdate('''
      UPDATE dividas
      SET valor_pago = valor, pago = 1, data_pagamento = ?
      WHERE pessoa_id = ? AND valor_pago < valor
    ''', [DateTime.now().toIso8601String(), pessoaId]);
  }
}
