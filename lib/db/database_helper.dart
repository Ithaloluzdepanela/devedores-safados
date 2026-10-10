import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';
import '../models/pessoa.dart';
import '../models/conta.dart';
import '../models/divida.dart';
import '../models/auditoria.dart';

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
        version: 4,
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
    await _criarTabelaAuditoria(db);
    await _criarTabelaSnapshot(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
          'ALTER TABLE dividas ADD COLUMN valor_pago REAL NOT NULL DEFAULT 0');
      // Backfill: linhas com pago=1 viram totalmente pagas.
      await db.execute('UPDATE dividas SET valor_pago = valor WHERE pago = 1');
    }
    if (oldVersion < 3) {
      await _criarTabelaAuditoria(db);
    }
    if (oldVersion < 4) {
      await db.execute(
          'ALTER TABLE auditoria ADD COLUMN desfeito INTEGER NOT NULL DEFAULT 0');
      await _criarTabelaSnapshot(db);
    }
  }

  Future<void> _criarTabelaAuditoria(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS auditoria (
        id TEXT PRIMARY KEY,
        tipo TEXT NOT NULL,
        pessoa_nome TEXT,
        descricao TEXT NOT NULL,
        valor REAL,
        data_hora TEXT NOT NULL,
        desfeito INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_auditoria_data ON auditoria(data_hora)');
  }

  Future<void> _criarTabelaSnapshot(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS auditoria_snapshot (
        id TEXT PRIMARY KEY,
        evento_id TEXT NOT NULL REFERENCES auditoria(id) ON DELETE CASCADE,
        divida_id TEXT NOT NULL,
        valor_pago_anterior REAL NOT NULL,
        pago_anterior INTEGER NOT NULL,
        data_pagamento_anterior TEXT
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_snapshot_evento ON auditoria_snapshot(evento_id)');
  }

  /// Registra um evento na trilha de auditoria. Nunca lança — um erro ao
  /// gravar o log não deve impedir a operação de negócio que o originou.
  /// Se `snapshots` for informado, guarda o estado anterior de cada dívida
  /// afetada, permitindo desfazer o evento inteiro depois com um clique.
  /// Retorna o id do evento criado (ou null se o registro falhou).
  Future<String?> _registrarEvento(
    DatabaseExecutor tx,
    TipoEvento tipo, {
    String? pessoaNome,
    required String descricao,
    double? valor,
    List<({
      String dividaId,
      double valorPagoAnterior,
      bool pagoAnterior,
      String? dataPagamentoAnterior,
    })>? snapshots,
  }) async {
    try {
      final eventoId = const Uuid().v4();
      await tx.insert('auditoria', {
        'id': eventoId,
        'tipo': tipo.name,
        'pessoa_nome': pessoaNome,
        'descricao': descricao,
        'valor': valor,
        'data_hora': DateTime.now().toIso8601String(),
        'desfeito': 0,
      });
      if (snapshots != null) {
        for (final s in snapshots) {
          await tx.insert('auditoria_snapshot', {
            'id': const Uuid().v4(),
            'evento_id': eventoId,
            'divida_id': s.dividaId,
            'valor_pago_anterior': s.valorPagoAnterior,
            'pago_anterior': s.pagoAnterior ? 1 : 0,
            'data_pagamento_anterior': s.dataPagamentoAnterior,
          });
        }
      }
      return eventoId;
    } catch (_) {
      // Log não pode derrubar a operação principal.
      return null;
    }
  }

  /// Desfaz um evento reversível: restaura `valor_pago`/`pago`/
  /// `data_pagamento` de cada dívida afetada para o estado gravado no
  /// snapshot, e marca o evento como desfeito. Dívidas que foram
  /// excluídas depois do evento são ignoradas (não há como restaurar o
  /// que não existe mais). Lança se o evento não existir ou não tiver
  /// snapshot.
  Future<void> desfazerEvento(String eventoId) async {
    final database = await db;
    await database.transaction((tx) async {
      final eventoRows = await tx.query('auditoria',
          where: 'id = ?', whereArgs: [eventoId]);
      if (eventoRows.isEmpty) {
        throw StateError('Evento não encontrado.');
      }
      final evento = eventoRows.first;
      if ((evento['desfeito'] as int) == 1) {
        throw StateError('Evento já foi desfeito.');
      }
      final snapshots = await tx.query('auditoria_snapshot',
          where: 'evento_id = ?', whereArgs: [eventoId]);
      if (snapshots.isEmpty) {
        throw StateError('Este evento não pode ser desfeito.');
      }
      var restauradas = 0;
      for (final s in snapshots) {
        final dividaId = s['divida_id'] as String;
        final existe = await tx.query('dividas',
            columns: ['id'], where: 'id = ?', whereArgs: [dividaId]);
        if (existe.isEmpty) continue;
        await tx.update(
          'dividas',
          {
            'valor_pago': s['valor_pago_anterior'],
            'pago': s['pago_anterior'],
            'data_pagamento': s['data_pagamento_anterior'],
          },
          where: 'id = ?',
          whereArgs: [dividaId],
        );
        restauradas++;
      }
      await tx.update(
        'auditoria',
        {'desfeito': 1},
        where: 'id = ?',
        whereArgs: [eventoId],
      );
      await _registrarEvento(
        tx,
        TipoEvento.eventoDesfeito,
        pessoaNome: evento['pessoa_nome'] as String?,
        descricao:
            '"${evento['descricao']}" desfeito · $restauradas '
            'dívida${restauradas == 1 ? "" : "s"} restaurada${restauradas == 1 ? "" : "s"}',
        valor: evento['valor'] == null
            ? null
            : (evento['valor'] as num).toDouble(),
      );
    });
  }

  /// Formatação simples de moeda para descrições de auditoria (sem
  /// depender de `intl`/locale — é só texto de log, não de UI final).
  String _fmt(double v) => 'R\$ ${v.toStringAsFixed(2).replaceAll('.', ',')}';

  Future<String?> _nomePessoa(DatabaseExecutor tx, String pessoaId) async {
    final rows = await tx.query('pessoas',
        columns: ['nome'], where: 'id = ?', whereArgs: [pessoaId]);
    return rows.isEmpty ? null : rows.first['nome'] as String?;
  }

  /// Histórico completo de eventos (lançamentos e pagamentos), do mais
  /// recente para o mais antigo. Serve como trilha de auditoria: permite
  /// ver tanto o que foi dado (contas/dívidas lançadas) quanto o que foi
  /// pago (pagamentos, abatimentos, quitações).
  Future<List<EventoAuditoria>> listarAuditoria({int? limite}) async {
    final database = await db;
    final rows = await database.rawQuery('''
      SELECT a.*,
        (SELECT COUNT(*) FROM auditoria_snapshot s WHERE s.evento_id = a.id) AS tem_snapshot
      FROM auditoria a
      ORDER BY a.data_hora DESC
      ${limite != null ? 'LIMIT $limite' : ''}
    ''');
    return rows.map((r) => EventoAuditoria.fromMap(r)).toList();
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
    await database.transaction((tx) async {
      await tx.insert('pessoas', p.toMap());
      await _registrarEvento(
        tx,
        TipoEvento.pessoaAdicionada,
        pessoaNome: p.nome,
        descricao: '${p.nome.toUpperCase()} adicionado(a)',
      );
    });
  }

  Future<void> deletarPessoa(String id) async {
    final database = await db;
    await database.transaction((tx) async {
      final nome = await _nomePessoa(tx, id);
      await tx.delete('pessoas', where: 'id = ?', whereArgs: [id]);
      await _registrarEvento(
        tx,
        TipoEvento.pessoaRemovida,
        pessoaNome: nome,
        descricao: '${(nome ?? 'PESSOA').toUpperCase()} removido(a), com todas as dívidas',
      );
    });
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
      final rows = await tx.rawQuery('''
        SELECT d.valor, d.valor_pago, d.pessoa_id, c.descricao AS conta_descricao
        FROM dividas d JOIN contas c ON c.id = d.conta_id
        WHERE d.id = ?
      ''', [dividaId]);
      if (rows.isEmpty) return;
      final valorAntigo = (rows.first['valor'] as num).toDouble();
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
      final nome = await _nomePessoa(tx, rows.first['pessoa_id'] as String);
      await _registrarEvento(
        tx,
        TipoEvento.valorEditado,
        pessoaNome: nome,
        descricao:
            '${(rows.first['conta_descricao'] as String).toUpperCase()}: '
            'de ${_fmt(valorAntigo)} para ${_fmt(novoValor)}',
        valor: novoValor,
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
      final nomes = <String>[];
      for (final entry in valoresPorPessoa.entries) {
        if (entry.value <= 0) continue;
        final divida = Divida(
          id: '${conta.id}_${entry.key}',
          contaId: conta.id,
          pessoaId: entry.key,
          valor: entry.value,
        );
        await tx.insert('dividas', divida.toMap());
        final nome = await _nomePessoa(tx, entry.key);
        if (nome != null) nomes.add(nome);
      }
      await _registrarEvento(
        tx,
        TipoEvento.contaLancada,
        descricao:
            '${conta.descricao.toUpperCase()} · rateada entre ${nomes.join(', ')}',
        valor: conta.valorTotal,
      );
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
      final rows = await tx.rawQuery('''
        SELECT d.valor, d.valor_pago, d.pago, d.data_pagamento, d.pessoa_id,
               c.descricao AS conta_descricao
        FROM dividas d JOIN contas c ON c.id = d.conta_id
        WHERE d.id = ?
      ''', [dividaId]);
      if (rows.isEmpty) return;
      final total = (rows.first['valor'] as num).toDouble();
      final atual = (rows.first['valor_pago'] as num).toDouble();
      final pagoAnterior = (rows.first['pago'] as int) == 1;
      final dataPagamentoAnterior = rows.first['data_pagamento'] as String?;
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
      final nome = await _nomePessoa(tx, rows.first['pessoa_id'] as String);
      await _registrarEvento(
        tx,
        quitado ? TipoEvento.dividaQuitada : TipoEvento.pagamentoParcial,
        pessoaNome: nome,
        descricao:
            '${(rows.first['conta_descricao'] as String).toUpperCase()}'
            '${quitado ? " · quitada" : ""}',
        valor: valor,
        snapshots: [
          (
            dividaId: dividaId,
            valorPagoAnterior: atual,
            pagoAnterior: pagoAnterior,
            dataPagamentoAnterior: dataPagamentoAnterior,
          ),
        ],
      );
    });
  }

  Future<void> desfazerPagamento(String dividaId) async {
    final database = await db;
    await database.transaction((tx) async {
      final rows = await tx.rawQuery('''
        SELECT d.valor_pago, d.pessoa_id, c.descricao AS conta_descricao
        FROM dividas d JOIN contas c ON c.id = d.conta_id
        WHERE d.id = ?
      ''', [dividaId]);
      await tx.update(
        'dividas',
        {'valor_pago': 0, 'pago': 0, 'data_pagamento': null},
        where: 'id = ?',
        whereArgs: [dividaId],
      );
      if (rows.isEmpty) return;
      final pagoAnterior = (rows.first['valor_pago'] as num).toDouble();
      final nome = await _nomePessoa(tx, rows.first['pessoa_id'] as String);
      await _registrarEvento(
        tx,
        TipoEvento.pagamentoDesfeito,
        pessoaNome: nome,
        descricao:
            '${(rows.first['conta_descricao'] as String).toUpperCase()} · '
            'pagamento de ${_fmt(pagoAnterior)} desfeito',
        valor: pagoAnterior,
      );
    });
  }

  Future<void> deletarDivida(String dividaId) async {
    final database = await db;
    await database.transaction((tx) async {
      final rows = await tx.rawQuery('''
        SELECT d.valor, d.pessoa_id, c.descricao AS conta_descricao
        FROM dividas d JOIN contas c ON c.id = d.conta_id
        WHERE d.id = ?
      ''', [dividaId]);
      await tx.delete('dividas', where: 'id = ?', whereArgs: [dividaId]);
      if (rows.isEmpty) return;
      final nome = await _nomePessoa(tx, rows.first['pessoa_id'] as String);
      await _registrarEvento(
        tx,
        TipoEvento.dividaExcluida,
        pessoaNome: nome,
        descricao: (rows.first['conta_descricao'] as String).toUpperCase(),
        valor: (rows.first['valor'] as num).toDouble(),
      );
    });
  }

  Future<void> deletarDividas(List<String> dividaIds) async {
    if (dividaIds.isEmpty) return;
    final database = await db;
    final placeholders = List.filled(dividaIds.length, '?').join(',');
    await database.transaction((tx) async {
      final rows = await tx.rawQuery('''
        SELECT d.valor, d.pessoa_id, c.descricao AS conta_descricao
        FROM dividas d JOIN contas c ON c.id = d.conta_id
        WHERE d.id IN ($placeholders)
      ''', dividaIds);
      await tx.delete('dividas',
          where: 'id IN ($placeholders)', whereArgs: dividaIds);
      for (final r in rows) {
        final nome = await _nomePessoa(tx, r['pessoa_id'] as String);
        await _registrarEvento(
          tx,
          TipoEvento.dividaExcluida,
          pessoaNome: nome,
          descricao: (r['conta_descricao'] as String).toUpperCase(),
          valor: (r['valor'] as num).toDouble(),
        );
      }
    });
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
      final nome = await _nomePessoa(tx, pessoaId);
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
        await _registrarEvento(
          tx,
          TipoEvento.dividaAvulsaLancada,
          pessoaNome: nome,
          descricao: conta.descricao.toUpperCase(),
          valor: item.valor,
        );
      }
    });
  }

  /// Marca a dívida como totalmente paga (atalho).
  Future<void> quitarDivida(String dividaId) async {
    final database = await db;
    await database.transaction((tx) async {
      final rows = await tx.rawQuery('''
        SELECT d.valor, d.valor_pago, d.pago, d.data_pagamento, d.pessoa_id,
               c.descricao AS conta_descricao
        FROM dividas d JOIN contas c ON c.id = d.conta_id
        WHERE d.id = ?
      ''', [dividaId]);
      if (rows.isEmpty) return;
      final total = (rows.first['valor'] as num).toDouble();
      final pagoAntes = (rows.first['valor_pago'] as num).toDouble();
      final jaQuitada = pagoAntes >= total - 0.001;
      final pagoAnterior = (rows.first['pago'] as int) == 1;
      final dataPagamentoAnterior = rows.first['data_pagamento'] as String?;
      await tx.rawUpdate('''
        UPDATE dividas
        SET valor_pago = valor, pago = 1, data_pagamento = ?
        WHERE id = ?
      ''', [DateTime.now().toIso8601String(), dividaId]);
      final nome = await _nomePessoa(tx, rows.first['pessoa_id'] as String);
      await _registrarEvento(
        tx,
        TipoEvento.dividaQuitada,
        pessoaNome: nome,
        descricao:
            '${(rows.first['conta_descricao'] as String).toUpperCase()} · quitada',
        valor: total - pagoAntes,
        // Já estava quitada: não há nada de novo pra desfazer.
        snapshots: jaQuitada
            ? null
            : [
                (
                  dividaId: dividaId,
                  valorPagoAnterior: pagoAntes,
                  pagoAnterior: pagoAnterior,
                  dataPagamentoAnterior: dataPagamentoAnterior,
                ),
              ],
      );
    });
  }

  /// Marca todas as dívidas em aberto de uma pessoa como totalmente pagas.
  Future<void> quitarTodasDividasDaPessoa(String pessoaId) async {
    final database = await db;
    await database.transaction((tx) async {
      final pendentes = await tx.query(
        'dividas',
        columns: ['id', 'valor', 'valor_pago', 'pago', 'data_pagamento'],
        where: 'pessoa_id = ? AND valor_pago < valor',
        whereArgs: [pessoaId],
      );
      if (pendentes.isEmpty) return;
      final totalAbatido = pendentes.fold<double>(
          0,
          (s, r) =>
              s +
              ((r['valor'] as num).toDouble() -
                  (r['valor_pago'] as num).toDouble()));
      final snapshots = pendentes
          .map((r) => (
                dividaId: r['id'] as String,
                valorPagoAnterior: (r['valor_pago'] as num).toDouble(),
                pagoAnterior: (r['pago'] as int) == 1,
                dataPagamentoAnterior: r['data_pagamento'] as String?,
              ))
          .toList();
      await tx.rawUpdate('''
        UPDATE dividas
        SET valor_pago = valor, pago = 1, data_pagamento = ?
        WHERE pessoa_id = ? AND valor_pago < valor
      ''', [DateTime.now().toIso8601String(), pessoaId]);
      final nome = await _nomePessoa(tx, pessoaId);
      await _registrarEvento(
        tx,
        TipoEvento.dividaQuitada,
        pessoaNome: nome,
        descricao: 'TODAS AS DÍVIDAS EM ABERTO QUITADAS DE UMA VEZ '
            '(${snapshots.length} dívida${snapshots.length == 1 ? "" : "s"})',
        valor: totalAbatido,
        snapshots: snapshots,
      );
    });
  }

  /// Abate um valor único do total em aberto de uma pessoa, distribuindo
  /// entre as dívidas pendentes da mais antiga para a mais nova até o
  /// valor se esgotar. Retorna o quanto sobrou (não aplicado) caso o
  /// valor informado seja maior que o total em aberto.
  Future<double> abaterValorDaPessoa(String pessoaId, double valor) async {
    if (valor <= 0) return 0;
    final database = await db;
    double restante = valor;
    await database.transaction((tx) async {
      final rows = await tx.rawQuery('''
        SELECT d.id, d.valor, d.valor_pago, d.pago, d.data_pagamento
        FROM dividas d
        JOIN contas c ON c.id = d.conta_id
        WHERE d.pessoa_id = ? AND d.valor_pago < d.valor
        ORDER BY c.data ASC
      ''', [pessoaId]);
      final snapshots = <({
        String dividaId,
        double valorPagoAnterior,
        bool pagoAnterior,
        String? dataPagamentoAnterior,
      })>[];
      for (final r in rows) {
        if (restante <= 0.001) break;
        final total = (r['valor'] as num).toDouble();
        final pago = (r['valor_pago'] as num).toDouble();
        final emAberto = total - pago;
        final aplicar = restante >= emAberto ? emAberto : restante;
        final novoPago = pago + aplicar;
        final quitado = novoPago >= total - 0.001;
        snapshots.add((
          dividaId: r['id'] as String,
          valorPagoAnterior: pago,
          pagoAnterior: (r['pago'] as int) == 1,
          dataPagamentoAnterior: r['data_pagamento'] as String?,
        ));
        await tx.update(
          'dividas',
          {
            'valor_pago': novoPago,
            'pago': quitado ? 1 : 0,
            'data_pagamento':
                quitado ? DateTime.now().toIso8601String() : null,
          },
          where: 'id = ?',
          whereArgs: [r['id']],
        );
        restante -= aplicar;
      }
      final aplicado = valor - restante;
      if (aplicado > 0.001) {
        final nome = await _nomePessoa(tx, pessoaId);
        await _registrarEvento(
          tx,
          TipoEvento.abatimento,
          pessoaNome: nome,
          descricao: 'Abatimento de ${_fmt(aplicado)} distribuído entre as '
              'dívidas em aberto'
              '${restante > 0.001 ? " (sobraram ${_fmt(restante)} sem aplicar)" : ""}',
          valor: aplicado,
          snapshots: snapshots,
        );
      }
    });
    return restante;
  }
}
