import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../db/database_helper.dart';
import '../models/auditoria.dart';
import '../theme.dart';

/// Trilha de auditoria: todos os eventos de lançamento e pagamento, em
/// ordem cronológica, pra servir como registro do que foi dado e do que
/// já foi pago.
class AuditoriaScreen extends StatefulWidget {
  const AuditoriaScreen({super.key});

  @override
  State<AuditoriaScreen> createState() => _AuditoriaScreenState();
}

enum _Filtro { todos, dados, pagos }

class _AuditoriaScreenState extends State<AuditoriaScreen> {
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final _dataHora = DateFormat('dd/MM/yyyy · HH:mm');
  late Future<List<EventoAuditoria>> _eventos;
  _Filtro _filtro = _Filtro.todos;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  void _carregar() {
    setState(() {
      _eventos = DatabaseHelper.instance.listarAuditoria();
    });
  }

  Future<void> _confirmarDesfazer(EventoAuditoria evento) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('DESFAZER EVENTO', style: GoogleFonts.anton(letterSpacing: 2)),
        content: Text(
          'Vai restaurar o estado anterior de todas as dívidas afetadas por:\n\n'
          '"${evento.descricao}"\n\n'
          'Essa ação cria um novo registro de auditoria e não pode ser '
          'desfeita de volta.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('DESFAZER'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await DatabaseHelper.instance.desfazerEvento(evento.id);
      _carregar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('EVENTO DESFEITO.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('NÃO FOI POSSÍVEL DESFAZER: $e')),
      );
    }
  }

  List<EventoAuditoria> _aplicarFiltro(List<EventoAuditoria> lista) {
    switch (_filtro) {
      case _Filtro.todos:
        return lista;
      case _Filtro.dados:
        return lista.where((e) => e.tipoEvento.ehEntrada).toList();
      case _Filtro.pagos:
        return lista.where((e) => !e.tipoEvento.ehEntrada).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AUDITORIA'),
      ),
      body: FutureBuilder<List<EventoAuditoria>>(
        future: _eventos,
        builder: (ctx, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final todos = snap.data!;
          final lista = _aplicarFiltro(todos);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: _FiltroChip(
                        label: 'TODOS',
                        selecionado: _filtro == _Filtro.todos,
                        onTap: () => setState(() => _filtro = _Filtro.todos),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _FiltroChip(
                        label: 'DADO',
                        selecionado: _filtro == _Filtro.dados,
                        onTap: () => setState(() => _filtro = _Filtro.dados),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _FiltroChip(
                        label: 'PAGO',
                        selecionado: _filtro == _Filtro.pagos,
                        onTap: () => setState(() => _filtro = _Filtro.pagos),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: lista.isEmpty
                    ? Center(
                        child: Text(
                          'NENHUM EVENTO REGISTRADO',
                          style: GoogleFonts.jetBrainsMono(
                            color: AppColors.inkDim,
                            letterSpacing: 2,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: lista.length,
                        itemBuilder: (ctx, i) => _EventoTile(
                          evento: lista[i],
                          moeda: _moeda,
                          dataHora: _dataHora,
                          onDesfazer: () => _confirmarDesfazer(lista[i]),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FiltroChip extends StatelessWidget {
  final String label;
  final bool selecionado;
  final VoidCallback onTap;
  const _FiltroChip({
    required this.label,
    required this.selecionado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selecionado ? AppColors.accent : AppColors.surface,
          border: Border.all(
            color: selecionado ? AppColors.accent : AppColors.border,
            width: 1.5,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.anton(
            color: selecionado ? AppColors.accentInk : AppColors.inkDim,
            letterSpacing: 2,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _EventoTile extends StatelessWidget {
  final EventoAuditoria evento;
  final NumberFormat moeda;
  final DateFormat dataHora;
  final VoidCallback onDesfazer;
  const _EventoTile({
    required this.evento,
    required this.moeda,
    required this.dataHora,
    required this.onDesfazer,
  });

  @override
  Widget build(BuildContext context) {
    final entrada = evento.tipoEvento.ehEntrada;
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 4,
              color: entrada ? AppColors.inkDim : AppColors.accent,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                color: entrada
                                    ? AppColors.surfaceAlt
                                    : AppColors.accent,
                                child: Text(
                                  evento.tipoEvento.label,
                                  style: GoogleFonts.jetBrainsMono(
                                    color: entrada
                                        ? AppColors.inkDim
                                        : AppColors.accentInk,
                                    fontSize: 9,
                                    letterSpacing: 1.2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (evento.pessoaNome != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  evento.pessoaNome!.toUpperCase(),
                                  style: GoogleFonts.anton(
                                    color: AppColors.ink,
                                    fontSize: 13,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ],
                              if (evento.desfeito) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                        color: AppColors.inkDim, width: 1),
                                  ),
                                  child: Text(
                                    'DESFEITO',
                                    style: GoogleFonts.jetBrainsMono(
                                      color: AppColors.inkDim,
                                      fontSize: 9,
                                      letterSpacing: 1.2,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            evento.descricao,
                            style: GoogleFonts.jetBrainsMono(
                              color: AppColors.ink,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            dataHora.format(evento.dataHora),
                            style: GoogleFonts.jetBrainsMono(
                              color: AppColors.inkDim,
                              fontSize: 10,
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
                        if (evento.valor != null)
                          Text(
                            moeda.format(evento.valor),
                            style: GoogleFonts.jetBrainsMono(
                              color: entrada ? AppColors.ink : AppColors.accent,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        if (evento.podeDesfazer) ...[
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: onDesfazer,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                border:
                                    Border.all(color: AppColors.accent, width: 1.5),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.undo,
                                      size: 12, color: AppColors.accent),
                                  const SizedBox(width: 4),
                                  Text(
                                    'DESFAZER',
                                    style: GoogleFonts.anton(
                                      color: AppColors.accent,
                                      fontSize: 10,
                                      letterSpacing: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
