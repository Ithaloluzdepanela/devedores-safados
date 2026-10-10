import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../db/database_helper.dart';
import '../models/pessoa.dart';
import '../theme.dart';

class PessoaHistoricoScreen extends StatefulWidget {
  final Pessoa pessoa;
  const PessoaHistoricoScreen({super.key, required this.pessoa});

  @override
  State<PessoaHistoricoScreen> createState() => _PessoaHistoricoScreenState();
}

class _PessoaHistoricoScreenState extends State<PessoaHistoricoScreen> {
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final _data = DateFormat('dd/MM/yyyy');
  late Future<List<Map<String, Object?>>> _dividas;

  bool _modoSelecao = false;
  final Set<String> _selecionadas = {};

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  void _carregar() {
    setState(() {
      _dividas = DatabaseHelper.instance.listarDividasDaPessoa(widget.pessoa.id);
    });
  }

  void _entrarModoSelecao(String id) {
    setState(() {
      _modoSelecao = true;
      _selecionadas.add(id);
    });
  }

  void _alternarSelecao(String id) {
    setState(() {
      if (_selecionadas.contains(id)) {
        _selecionadas.remove(id);
      } else {
        _selecionadas.add(id);
      }
      if (_selecionadas.isEmpty) _modoSelecao = false;
    });
  }

  void _cancelarSelecao() {
    setState(() {
      _modoSelecao = false;
      _selecionadas.clear();
    });
  }

  Future<void> _excluirSelecionadas() async {
    final qtd = _selecionadas.length;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'EXCLUIR $qtd ${qtd == 1 ? "DÍVIDA" : "DÍVIDAS"}',
          style: GoogleFonts.anton(letterSpacing: 2),
        ),
        content: const Text(
          'Tem certeza que deseja excluir os itens selecionados? '
          'Essa ação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('EXCLUIR'),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      await DatabaseHelper.instance.deletarDividas(_selecionadas.toList());
      _cancelarSelecao();
      _carregar();
    }
  }

  Future<void> _adicionarMultiplas() async {
    final itens = await showDialog<List<({String descricao, double valor})>>(
      context: context,
      builder: (ctx) => _AdicionarDividasDialog(pessoaNome: widget.pessoa.nome),
    );
    if (itens != null && itens.isNotEmpty) {
      await DatabaseHelper.instance.lancarDividasAvulsas(
        pessoaId: widget.pessoa.id,
        itens: itens,
      );
      _carregar();
    }
  }

  Future<void> _dialogPagamento(Map<String, Object?> d) async {
    final valor = (d['valor'] as num).toDouble();
    final pago = (d['valor_pago'] as num).toDouble();
    final restante = valor - pago;
    final ctrl = TextEditingController(text: restante.toStringAsFixed(2));

    final result = await showDialog<_PagAction>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          (d['conta_descricao'] as String).toUpperCase(),
          style: GoogleFonts.anton(letterSpacing: 2),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _KV(k: 'VALOR', v: _moeda.format(valor)),
            if (pago > 0) _KV(k: 'JÁ PAGO', v: _moeda.format(pago)),
            _KV(
              k: 'RESTANTE',
              v: _moeda.format(restante),
              highlight: true,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              style: GoogleFonts.jetBrainsMono(
                  color: AppColors.accent,
                  fontWeight: FontWeight.w800,
                  fontSize: 18),
              decoration: const InputDecoration(
                labelText: 'QUANTO ESTÁ PAGANDO',
                prefixText: 'R\$ ',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCELAR'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, _PagAction.quitar),
            child: const Text('QUITAR TUDO'),
          ),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(ctrl.text.replaceAll(',', '.')) ?? 0;
              Navigator.pop(ctx, _PagAction.parcial(v));
            },
            child: const Text('REGISTRAR'),
          ),
        ],
      ),
    );

    if (result == null) return;
    if (result.tipo == _PagTipo.quitar) {
      await DatabaseHelper.instance.quitarDivida(d['id'] as String);
    } else if (result.valor != null && result.valor! > 0) {
      await DatabaseHelper.instance
          .registrarPagamento(d['id'] as String, result.valor!);
    }
    _carregar();
  }

  Future<void> _exportarResumo() async {
    final lista =
        await DatabaseHelper.instance.listarDividasDaPessoa(widget.pessoa.id);
    final pendentes = lista.where((d) {
      final v = (d['valor'] as num).toDouble();
      final p = (d['valor_pago'] as num).toDouble();
      return p < v - 0.001;
    }).toList();

    if (pendentes.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('NENHUMA DÍVIDA EM ABERTO PARA EXPORTAR.')),
      );
      return;
    }

    final buf = StringBuffer();
    buf.writeln('RESUMO DE DÍVIDAS — ${widget.pessoa.nome.toUpperCase()}');
    buf.writeln(_data.format(DateTime.now()));
    buf.writeln();

    double total = 0;
    for (final d in pendentes) {
      final valor = (d['valor'] as num).toDouble();
      final pago = (d['valor_pago'] as num).toDouble();
      final restante = valor - pago;
      total += restante;
      final descricao = (d['conta_descricao'] as String).toUpperCase();
      buf.writeln('• $descricao — ${_moeda.format(restante)}');
    }

    buf.writeln();
    buf.writeln('TOTAL EM ABERTO: ${_moeda.format(total)}');

    final texto = buf.toString();
    await Clipboard.setData(ClipboardData(text: texto));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('RESUMO COPIADO PARA A ÁREA DE TRANSFERÊNCIA.')),
    );
  }

  Future<void> _dialogAbaterTotal(double totalAberto) async {
    final ctrl = TextEditingController();

    final valor = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'ABATER DO TOTAL',
          style: GoogleFonts.anton(letterSpacing: 2),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _KV(k: 'EM ABERTO', v: _moeda.format(totalAberto), highlight: true),
            const SizedBox(height: 16),
            Text(
              'O valor é distribuído automaticamente entre as dívidas '
              'em aberto, da mais antiga para a mais nova.',
              style: GoogleFonts.jetBrainsMono(
                color: AppColors.inkDim,
                fontSize: 11,
                letterSpacing: 0.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              style: GoogleFonts.jetBrainsMono(
                  color: AppColors.accent,
                  fontWeight: FontWeight.w800,
                  fontSize: 18),
              decoration: const InputDecoration(
                labelText: 'VALOR A ABATER',
                prefixText: 'R\$ ',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(ctrl.text.replaceAll(',', '.')) ?? 0;
              Navigator.pop(ctx, v);
            },
            child: const Text('ABATER'),
          ),
        ],
      ),
    );

    if (valor == null || valor <= 0) return;

    final sobrou = await DatabaseHelper.instance
        .abaterValorDaPessoa(widget.pessoa.id, valor);
    _carregar();

    if (sobrou > 0.001 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'ABATIDO O TOTAL EM ABERTO. SOBRARAM ${_moeda.format(sobrou)} NÃO APLICADOS.',
          ),
        ),
      );
    }
  }

  Future<void> _desfazer(String id) async {
    await DatabaseHelper.instance.desfazerPagamento(id);
    _carregar();
  }

  Future<void> _excluir(Map<String, Object?> d) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'EXCLUIR DÍVIDA',
          style: GoogleFonts.anton(letterSpacing: 2),
        ),
        content: Text(
          'Tem certeza que deseja excluir "${d['conta_descricao']}"? '
          'Essa ação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('EXCLUIR'),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      await DatabaseHelper.instance.deletarDivida(d['id'] as String);
      _carregar();
    }
  }

  Future<void> _editarValor(Map<String, Object?> d) async {
    final valorAtual = (d['valor'] as num).toDouble();
    final pago = (d['valor_pago'] as num).toDouble();
    final ctrl = TextEditingController(text: valorAtual.toStringAsFixed(2));

    final novo = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'EDITAR VALOR',
          style: GoogleFonts.anton(letterSpacing: 2),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              (d['conta_descricao'] as String).toUpperCase(),
              style: GoogleFonts.jetBrainsMono(
                color: AppColors.inkDim,
                fontSize: 11,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (pago > 0) ...[
              const SizedBox(height: 6),
              Text(
                'JÁ PAGO: ${_moeda.format(pago)}',
                style: GoogleFonts.jetBrainsMono(
                  color: AppColors.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                ),
              ),
              Text(
                '⚠ Reduzir abaixo de ${_moeda.format(pago)} marca a dívida como quitada.',
                style: GoogleFonts.jetBrainsMono(
                  color: AppColors.inkDim,
                  fontSize: 10,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              style: GoogleFonts.jetBrainsMono(
                color: AppColors.accent,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
              decoration: const InputDecoration(
                labelText: 'NOVO VALOR',
                prefixText: 'R\$ ',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(ctrl.text.replaceAll(',', '.')) ?? 0;
              Navigator.pop(ctx, v);
            },
            child: const Text('SALVAR'),
          ),
        ],
      ),
    );

    if (novo != null && novo > 0) {
      await DatabaseHelper.instance
          .atualizarValorDivida(d['id'] as String, novo);
      _carregar();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _modoSelecao
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'CANCELAR',
                onPressed: _cancelarSelecao,
              ),
              title: Text('${_selecionadas.length} SELECIONADA(S)'),
              actions: [
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'EXCLUIR SELECIONADAS',
                  onPressed: _excluirSelecionadas,
                ),
                const SizedBox(width: 8),
              ],
            )
          : AppBar(
              title: Text(widget.pessoa.nome.toUpperCase()),
              actions: [
                IconButton(
                  icon: const Icon(Icons.ios_share),
                  tooltip: 'EXPORTAR RESUMO',
                  onPressed: _exportarResumo,
                ),
                IconButton(
                  icon: const Icon(Icons.playlist_add),
                  tooltip: 'ADICIONAR DÍVIDAS',
                  onPressed: _adicionarMultiplas,
                ),
                const SizedBox(width: 8),
              ],
            ),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _dividas,
        builder: (ctx, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final lista = snap.data!;
          if (lista.isEmpty) {
            return Center(
              child: Text(
                'NENHUMA DÍVIDA REGISTRADA',
                style: GoogleFonts.jetBrainsMono(
                  color: AppColors.inkDim,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }
          double aberto = 0;
          for (final d in lista) {
            final v = (d['valor'] as num).toDouble();
            final p = (d['valor_pago'] as num).toDouble();
            if (p < v) aberto += v - p;
          }
          final devendo = aberto > 0;
          return Column(
            children: [
              if (devendo) const HazardStripes(),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                color: AppColors.bg,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            devendo ? 'EM ABERTO' : 'QUITADO',
                            style: GoogleFonts.jetBrainsMono(
                              color: AppColors.inkDim,
                              fontSize: 11,
                              letterSpacing: 3,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _moeda.format(aberto),
                            style: GoogleFonts.jetBrainsMono(
                              color: devendo ? AppColors.accent : AppColors.ink,
                              fontSize: 44,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (devendo)
                      FilledButton(
                        onPressed: () => _dialogAbaterTotal(aberto),
                        child: const Text('ABATER'),
                      ),
                  ],
                ),
              ),
              if (devendo) const HazardStripes(),
              Expanded(
                child: ListView.builder(
                  itemCount: lista.length,
                  itemBuilder: (ctx, i) {
                    final d = lista[i];
                    final valor = (d['valor'] as num).toDouble();
                    final pago = (d['valor_pago'] as num).toDouble();
                    final quitado = pago >= valor - 0.001;
                    final parcial = pago > 0 && !quitado;
                    final dataConta = DateTime.parse(d['conta_data'] as String);
                    final id = d['id'] as String;
                    final selecionada = _selecionadas.contains(id);

                    return InkWell(
                      onTap: _modoSelecao ? () => _alternarSelecao(id) : null,
                      onLongPress: () => _entrarModoSelecao(id),
                      child: Container(
                      color: selecionada ? AppColors.surfaceAlt : null,
                      decoration: const BoxDecoration(
                        border: Border(
                            bottom: BorderSide(
                                color: AppColors.border, width: 1)),
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          children: [
                            Container(
                              width: 4,
                              color: quitado
                                  ? AppColors.border
                                  : AppColors.accent,
                            ),
                            if (_modoSelecao)
                              Padding(
                                padding: const EdgeInsets.only(left: 12),
                                child: Checkbox(
                                  value: selecionada,
                                  onChanged: (_) => _alternarSelecao(id),
                                ),
                              ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            (d['conta_descricao'] as String)
                                                .toUpperCase(),
                                            style: GoogleFonts.anton(
                                              color: quitado
                                                  ? AppColors.inkDim
                                                  : AppColors.ink,
                                              fontSize: 18,
                                              letterSpacing: 1.5,
                                              decoration: quitado
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${_data.format(dataConta)}  ·  ${_moeda.format(valor)}${parcial ? "  ·  PAGO ${_moeda.format(pago)} · FALTA ${_moeda.format(valor - pago)}" : ""}',
                                            style: GoogleFonts.jetBrainsMono(
                                              color: parcial
                                                  ? AppColors.accent
                                                  : AppColors.inkDim,
                                              fontSize: 11,
                                              letterSpacing: 1,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!_modoSelecao) ...[
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined,
                                            color: AppColors.inkDim, size: 18),
                                        tooltip: 'EDITAR VALOR',
                                        onPressed: () => _editarValor(d),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline,
                                            color: AppColors.inkDim, size: 18),
                                        tooltip: 'EXCLUIR',
                                        onPressed: () => _excluir(d),
                                      ),
                                      const SizedBox(width: 4),
                                      if (quitado)
                                        _PagoTag(onUndo: () =>
                                            _desfazer(d['id'] as String))
                                      else
                                        FilledButton(
                                          onPressed: () => _dialogPagamento(d),
                                          child: Text(parcial ? 'PAGAR +' : 'PAGAR'),
                                        ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PagoTag extends StatelessWidget {
  final VoidCallback onUndo;
  const _PagoTag({required this.onUndo});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onUndo,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.bg,
          border: Border.all(color: AppColors.accent, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'PAGO',
              style: GoogleFonts.anton(
                color: AppColors.accent,
                letterSpacing: 2,
                fontSize: 14,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.undo, size: 14, color: AppColors.inkDim),
          ],
        ),
      ),
    );
  }
}

class _KV extends StatelessWidget {
  final String k;
  final String v;
  final bool highlight;
  const _KV({required this.k, required this.v, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              k,
              style: GoogleFonts.jetBrainsMono(
                color: AppColors.inkDim,
                letterSpacing: 1.5,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            v,
            style: GoogleFonts.jetBrainsMono(
              color: highlight ? AppColors.accent : AppColors.ink,
              fontSize: highlight ? 18 : 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

enum _PagTipo { quitar, parcial }

class _PagAction {
  final _PagTipo tipo;
  final double? valor;
  const _PagAction._(this.tipo, this.valor);
  static const quitar = _PagAction._(_PagTipo.quitar, null);
  // ignore: non_constant_identifier_names
  static _PagAction parcial(double v) => _PagAction._(_PagTipo.parcial, v);
}

class _LinhaDivida {
  final TextEditingController descricaoCtrl = TextEditingController();
  final TextEditingController valorCtrl = TextEditingController();

  void dispose() {
    descricaoCtrl.dispose();
    valorCtrl.dispose();
  }
}

class _AdicionarDividasDialog extends StatefulWidget {
  final String pessoaNome;
  const _AdicionarDividasDialog({required this.pessoaNome});

  @override
  State<_AdicionarDividasDialog> createState() =>
      _AdicionarDividasDialogState();
}

class _AdicionarDividasDialogState extends State<_AdicionarDividasDialog> {
  final List<_LinhaDivida> _linhas = [_LinhaDivida()];

  @override
  void dispose() {
    for (final l in _linhas) {
      l.dispose();
    }
    super.dispose();
  }

  void _adicionarLinha() {
    setState(() => _linhas.add(_LinhaDivida()));
  }

  void _removerLinha(int i) {
    if (_linhas.length == 1) return;
    setState(() {
      _linhas[i].dispose();
      _linhas.removeAt(i);
    });
  }

  void _salvar() {
    final itens = <({String descricao, double valor})>[];
    for (final l in _linhas) {
      final descricao = l.descricaoCtrl.text.trim();
      final valor =
          double.tryParse(l.valorCtrl.text.replaceAll(',', '.')) ?? 0;
      if (descricao.isNotEmpty && valor > 0) {
        itens.add((descricao: descricao, valor: valor));
      }
    }
    if (itens.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('PREENCHA PELO MENOS UMA DÍVIDA VÁLIDA.')),
      );
      return;
    }
    Navigator.pop(context, itens);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'ADICIONAR DÍVIDAS · ${widget.pessoaNome.toUpperCase()}',
        style: GoogleFonts.anton(letterSpacing: 1.5, fontSize: 18),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < _linhas.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _linhas[i].descricaoCtrl,
                          decoration:
                              const InputDecoration(labelText: 'DESCRIÇÃO'),
                          style: GoogleFonts.jetBrainsMono(
                              color: AppColors.ink, fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _linhas[i].valorCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.,]')),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'VALOR',
                            prefixText: 'R\$ ',
                          ),
                          style: GoogleFonts.jetBrainsMono(
                            color: AppColors.accent,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close,
                            color: AppColors.inkDim, size: 18),
                        tooltip: 'REMOVER LINHA',
                        onPressed:
                            _linhas.length == 1 ? null : () => _removerLinha(i),
                      ),
                    ],
                  ),
                ),
              TextButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('ADICIONAR OUTRA LINHA'),
                onPressed: _adicionarLinha,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCELAR'),
        ),
        FilledButton(
          onPressed: _salvar,
          child: const Text('SALVAR TODAS'),
        ),
      ],
    );
  }
}
