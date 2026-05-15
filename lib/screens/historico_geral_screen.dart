import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import '../db/database_helper.dart';
import '../theme.dart';

class HistoricoGeralScreen extends StatefulWidget {
  const HistoricoGeralScreen({super.key});

  @override
  State<HistoricoGeralScreen> createState() => _HistoricoGeralScreenState();
}

class _HistoricoGeralScreenState extends State<HistoricoGeralScreen> {
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final _data = DateFormat('dd/MM/yyyy');
  late Future<_DadosGeral> _dados;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  void _carregar() {
    setState(() {
      _dados = _buscar();
    });
  }

  Future<_DadosGeral> _buscar() async {
    final contas = await DatabaseHelper.instance.listarContasGeral();
    final totais = await DatabaseHelper.instance.totaisGerais();
    return _DadosGeral(contas: contas, totais: totais);
  }

  Future<void> _editarDescricao(Map<String, Object?> c) async {
    final atual = c['descricao'] as String;
    final ctrl = TextEditingController(text: atual);
    final novo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('EDITAR DESCRIÇÃO',
            style: GoogleFonts.anton(letterSpacing: 2)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'DESCRIÇÃO'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('SALVAR'),
          ),
        ],
      ),
    );
    if (novo != null && novo.isNotEmpty && novo != atual) {
      await DatabaseHelper.instance
          .atualizarContaDescricao(c['id'] as String, novo);
      _carregar();
    }
  }

  Future<void> _exportar() async {
    final csv = await DatabaseHelper.instance.exportarCsv();
    final dir = Directory(p.join(
      Platform.environment['USERPROFILE'] ?? Directory.systemTemp.path,
      'Downloads',
    ));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File(p.join(dir.path, 'devedores_safados_$stamp.csv'));
    await file.writeAsString(csv);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('EXPORTADO: ${file.path}'),
        action: SnackBarAction(
          label: 'COPIAR',
          onPressed: () => Clipboard.setData(ClipboardData(text: file.path)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('HISTÓRICO'),
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download),
            tooltip: 'EXPORTAR CSV',
            onPressed: _exportar,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: FutureBuilder<_DadosGeral>(
        future: _dados,
        builder: (ctx, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final d = snap.data!;
          if (d.contas.isEmpty) {
            return Center(
              child: Text(
                'NENHUMA CONTA LANÇADA',
                style: GoogleFonts.jetBrainsMono(
                  color: AppColors.inkDim,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }
          return Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _StatBox(
                      label: 'PENDENTE',
                      valor: _moeda.format(d.totais['pendente']),
                      destaque: true,
                    ),
                  ),
                  Expanded(
                    child: _StatBox(
                      label: 'PAGO',
                      valor: _moeda.format(d.totais['pago']),
                      destaque: false,
                    ),
                  ),
                ],
              ),
              const HazardStripes(),
              Expanded(
                child: ListView.builder(
                  itemCount: d.contas.length,
                  itemBuilder: (ctx, i) {
                    final c = d.contas[i];
                    final pendente = ((c['pendente'] as num?) ?? 0).toDouble();
                    final pago = ((c['pago'] as num?) ?? 0).toDouble();
                    final valorTotal = (c['valor_total'] as num).toDouble();
                    final qtd = c['qtd_dividas'] as int;
                    final data = DateTime.parse(c['data'] as String);
                    final temPendente = pendente > 0;

                    return Container(
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(
                            color: AppColors.border, width: 1)),
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          children: [
                            Container(
                              width: 4,
                              color: temPendente
                                  ? AppColors.accent
                                  : AppColors.border,
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            (c['descricao'] as String).toUpperCase(),
                                            style: GoogleFonts.anton(
                                              color: AppColors.ink,
                                              fontSize: 18,
                                              letterSpacing: 1.5,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${_data.format(data)}  ·  ${_moeda.format(valorTotal)}  ·  $qtd PESSOA${qtd == 1 ? "" : "S"}',
                                            style: GoogleFonts.jetBrainsMono(
                                              color: AppColors.inkDim,
                                              fontSize: 11,
                                              letterSpacing: 1,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        if (temPendente)
                                          Text(
                                            _moeda.format(pendente),
                                            style: GoogleFonts.jetBrainsMono(
                                              color: AppColors.accent,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        if (pago > 0)
                                          Text(
                                            'PAGO ${_moeda.format(pago)}',
                                            style: GoogleFonts.jetBrainsMono(
                                              color: AppColors.inkDim,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              letterSpacing: 1,
                                            ),
                                          ),
                                      ],
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined,
                                          color: AppColors.inkDim, size: 18),
                                      tooltip: 'EDITAR DESCRIÇÃO',
                                      onPressed: () => _editarDescricao(c),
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

class _DadosGeral {
  final List<Map<String, Object?>> contas;
  final Map<String, double> totais;
  _DadosGeral({required this.contas, required this.totais});
}

class _StatBox extends StatelessWidget {
  final String label;
  final String valor;
  final bool destaque;
  const _StatBox({required this.label, required this.valor, required this.destaque});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      decoration: BoxDecoration(
        color: destaque ? AppColors.bg : AppColors.surface,
        border: Border(
          right: destaque
              ? const BorderSide(color: AppColors.border, width: 1)
              : BorderSide.none,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.jetBrainsMono(
              color: AppColors.inkDim,
              fontSize: 10,
              letterSpacing: 2.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            valor,
            style: GoogleFonts.jetBrainsMono(
              color: destaque ? AppColors.accent : AppColors.ink,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}
