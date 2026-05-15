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

  Future<void> _desfazer(String id) async {
    await DatabaseHelper.instance.desfazerPagamento(id);
    _carregar();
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
      appBar: AppBar(title: Text(widget.pessoa.nome.toUpperCase())),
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

                    return Container(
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
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined,
                                          color: AppColors.inkDim, size: 18),
                                      tooltip: 'EDITAR VALOR',
                                      onPressed: () => _editarValor(d),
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
                                ),
                              ),
                            ),
                          ],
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
