import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../db/database_helper.dart';
import '../models/conta.dart';
import '../models/pessoa.dart';
import '../theme.dart';

class LancarContaScreen extends StatefulWidget {
  const LancarContaScreen({super.key});

  @override
  State<LancarContaScreen> createState() => _LancarContaScreenState();
}

class _LancarContaScreenState extends State<LancarContaScreen> {
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final _descricaoCtrl = TextEditingController();
  final _valorCtrl = TextEditingController();
  final _meuValorCtrl = TextEditingController();

  List<Pessoa> _pessoas = [];
  final Set<String> _selecionadas = {};
  final Map<String, TextEditingController> _valorPorPessoa = {};
  bool _divisaoManual = false;
  bool _euDivido = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final lista = await DatabaseHelper.instance.listarPessoasSimples();
    setState(() {
      _pessoas = lista;
      for (final p in lista) {
        _valorPorPessoa[p.id] = TextEditingController();
      }
    });
  }

  double get _valorTotal => _parse(_valorCtrl.text);
  double get _meuValor => _parse(_meuValorCtrl.text);
  double _parse(String s) => double.tryParse(s.replaceAll(',', '.')) ?? 0;

  void _recalcularDivisaoIgual() {
    if (_divisaoManual) return;
    if (_selecionadas.isEmpty || _valorTotal <= 0) {
      for (final c in _valorPorPessoa.values) {
        c.text = '';
      }
      _meuValorCtrl.text = '';
      return;
    }
    final participantes = _selecionadas.length + (_euDivido ? 1 : 0);
    final partes = _valorTotal / participantes;
    if (_euDivido) {
      _meuValorCtrl.text = partes.toStringAsFixed(2);
    } else {
      _meuValorCtrl.text = '';
    }
    for (final p in _pessoas) {
      if (_selecionadas.contains(p.id)) {
        _valorPorPessoa[p.id]!.text = partes.toStringAsFixed(2);
      } else {
        _valorPorPessoa[p.id]!.text = '';
      }
    }
  }

  double _somaIndividual() {
    double s = _meuValor;
    for (final id in _selecionadas) {
      s += _parse(_valorPorPessoa[id]?.text ?? '');
    }
    return s;
  }

  Future<void> _salvar() async {
    final descricao = _descricaoCtrl.text.trim();
    if (descricao.isEmpty || _valorTotal <= 0 || _selecionadas.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PREENCHA DESCRIÇÃO, VALOR E SELECIONE PESSOAS.')),
      );
      return;
    }
    final valores = <String, double>{};
    for (final id in _selecionadas) {
      final v = _parse(_valorPorPessoa[id]!.text);
      if (v > 0) valores[id] = v;
    }
    if (valores.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('NENHUM VALOR LANÇADO PARA TERCEIROS.')),
      );
      return;
    }

    final conta = Conta(
      id: const Uuid().v4(),
      descricao: descricao,
      valorTotal: _valorTotal,
      data: DateTime.now(),
    );
    await DatabaseHelper.instance.lancarConta(conta: conta, valoresPorPessoa: valores);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  void dispose() {
    _descricaoCtrl.dispose();
    _valorCtrl.dispose();
    _meuValorCtrl.dispose();
    for (final c in _valorPorPessoa.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final soma = _somaIndividual();
    final diff = (soma - _valorTotal).abs();
    final somaOk = diff < 0.01;

    return Scaffold(
      appBar: AppBar(
        title: const Text('LANÇAR CONTA'),
        actions: [
          IconButton(
            icon: const Icon(Icons.check, color: AppColors.accent),
            tooltip: 'SALVAR',
            onPressed: _salvar,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _pessoas.isEmpty
          ? Center(
              child: Text(
                'CADASTRE PESSOAS PRIMEIRO.',
                style: GoogleFonts.jetBrainsMono(
                  color: AppColors.inkDim,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _CampoLabel(label: 'DESCRIÇÃO'),
                const SizedBox(height: 6),
                TextField(
                  controller: _descricaoCtrl,
                  style: GoogleFonts.jetBrainsMono(
                      color: AppColors.ink, fontSize: 14),
                ),
                const SizedBox(height: 20),
                _CampoLabel(label: 'VALOR TOTAL'),
                const SizedBox(height: 6),
                TextField(
                  controller: _valorCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  style: GoogleFonts.jetBrainsMono(
                      color: AppColors.accent,
                      fontSize: 22,
                      fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(prefixText: 'R\$ '),
                  onChanged: (_) => setState(_recalcularDivisaoIgual),
                ),
                const SizedBox(height: 24),
                // Bloco "Meu valor"
                Container(
                  decoration: BoxDecoration(
                    color: _euDivido ? AppColors.accent : AppColors.surface,
                    border: Border.all(
                      color: _euDivido ? AppColors.accent : AppColors.border,
                      width: 2,
                    ),
                  ),
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Checkbox(
                            value: _euDivido,
                            checkColor: AppColors.accent,
                            fillColor: WidgetStateProperty.resolveWith((s) =>
                                s.contains(WidgetState.selected)
                                    ? AppColors.accentInk
                                    : AppColors.surface),
                            side: BorderSide(
                              color: _euDivido
                                  ? AppColors.accentInk
                                  : AppColors.inkDim,
                              width: 1.5,
                            ),
                            onChanged: (v) => setState(() {
                              _euDivido = v ?? false;
                              if (!_euDivido) _meuValorCtrl.text = '';
                              _recalcularDivisaoIgual();
                            }),
                          ),
                          Expanded(
                            child: Text(
                              'EU TAMBÉM DIVIDO',
                              style: GoogleFonts.anton(
                                color: _euDivido
                                    ? AppColors.accentInk
                                    : AppColors.ink,
                                letterSpacing: 2.5,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 130,
                            child: TextField(
                              controller: _meuValorCtrl,
                              enabled: _euDivido,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                              ],
                              style: GoogleFonts.jetBrainsMono(
                                color: _euDivido
                                    ? AppColors.accentInk
                                    : AppColors.inkDim,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: _euDivido
                                    ? AppColors.accentInk
                                    : AppColors.surface,
                                labelText: 'MEU VALOR',
                                labelStyle: GoogleFonts.jetBrainsMono(
                                  color: _euDivido
                                      ? AppColors.accent
                                      : AppColors.inkDim,
                                  fontSize: 10,
                                  letterSpacing: 1.5,
                                  fontWeight: FontWeight.w700,
                                ),
                                prefixText: 'R\$ ',
                                prefixStyle: GoogleFonts.jetBrainsMono(
                                  color: _euDivido
                                      ? AppColors.accent
                                      : AppColors.inkDim,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.zero,
                                  borderSide: BorderSide(
                                    color: _euDivido
                                        ? AppColors.accentInk
                                        : AppColors.border,
                                  ),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.zero,
                                  borderSide: BorderSide(
                                    color: _euDivido
                                        ? AppColors.accentInk
                                        : AppColors.border,
                                  ),
                                ),
                                focusedBorder: const OutlineInputBorder(
                                  borderRadius: BorderRadius.zero,
                                  borderSide: BorderSide(
                                      color: AppColors.accentInk, width: 2),
                                ),
                              ),
                              onChanged: (_) =>
                                  setState(() => _divisaoManual = true),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          'SUA PARTE ENTRA NO RATEIO MAS NÃO VIRA DÍVIDA',
                          style: GoogleFonts.jetBrainsMono(
                            color: _euDivido
                                ? AppColors.accentInk.withValues(alpha: 0.75)
                                : AppColors.inkDim,
                            fontSize: 10,
                            letterSpacing: 1.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _CampoLabel(label: 'QUEM DIVIDE'),
                    InkWell(
                      onTap: () => setState(() {
                        final todasSelecionadas =
                            _selecionadas.length == _pessoas.length;
                        if (todasSelecionadas) {
                          for (final p in _pessoas) {
                            _valorPorPessoa[p.id]!.text = '';
                          }
                          _selecionadas.clear();
                        } else {
                          _selecionadas
                              .addAll(_pessoas.map((p) => p.id));
                        }
                        _recalcularDivisaoIgual();
                      }),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: _pessoas.isNotEmpty &&
                                _selecionadas.length == _pessoas.length,
                            onChanged: (v) => setState(() {
                              if (v == true) {
                                _selecionadas
                                    .addAll(_pessoas.map((p) => p.id));
                              } else {
                                for (final p in _pessoas) {
                                  _valorPorPessoa[p.id]!.text = '';
                                }
                                _selecionadas.clear();
                              }
                              _recalcularDivisaoIgual();
                            }),
                          ),
                          Text(
                            'TODOS',
                            style: GoogleFonts.jetBrainsMono(
                              color: AppColors.inkDim,
                              fontSize: 11,
                              letterSpacing: 2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ..._pessoas.map((p) {
                  final sel = _selecionadas.contains(p.id);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: sel ? AppColors.surfaceAlt : AppColors.surface,
                      border: Border.all(
                        color: sel ? AppColors.accent : AppColors.border,
                        width: sel ? 2 : 1.5,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(
                      children: [
                        Checkbox(
                          value: sel,
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              _selecionadas.add(p.id);
                            } else {
                              _selecionadas.remove(p.id);
                              _valorPorPessoa[p.id]!.text = '';
                            }
                            _recalcularDivisaoIgual();
                          }),
                        ),
                        Expanded(
                          child: Text(
                            p.nome.toUpperCase(),
                            style: GoogleFonts.anton(
                              color: sel ? AppColors.ink : AppColors.inkDim,
                              letterSpacing: 2,
                              fontSize: 17,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 120,
                          child: TextField(
                            controller: _valorPorPessoa[p.id],
                            enabled: sel,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                            ],
                            style: GoogleFonts.jetBrainsMono(
                              color: sel ? AppColors.accent : AppColors.inkDim,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              prefixText: 'R\$ ',
                              prefixStyle: GoogleFonts.jetBrainsMono(
                                color: sel ? AppColors.accent : AppColors.inkDim,
                              ),
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: const UnderlineInputBorder(
                                borderSide: BorderSide(
                                    color: AppColors.accent, width: 2),
                              ),
                            ),
                            onChanged: (_) =>
                                setState(() => _divisaoManual = true),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 24),
                if (_selecionadas.isNotEmpty && _valorTotal > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: somaOk ? AppColors.accent : AppColors.danger,
                        width: 2,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'SOMA ${_moeda.format(soma)}',
                          style: GoogleFonts.jetBrainsMono(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          somaOk
                              ? '✓ BATE'
                              : 'Δ ${_moeda.format(soma - _valorTotal)}',
                          style: GoogleFonts.jetBrainsMono(
                            color: somaOk ? AppColors.accent : AppColors.danger,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_divisaoManual) ...[
                  const SizedBox(height: 12),
                  TextButton.icon(
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('VOLTAR PARA DIVISÃO IGUAL'),
                    onPressed: () => setState(() {
                      _divisaoManual = false;
                      _recalcularDivisaoIgual();
                    }),
                  ),
                ],
                const SizedBox(height: 80),
              ],
            ),
    );
  }
}

class _CampoLabel extends StatelessWidget {
  final String label;
  const _CampoLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 12, height: 2, color: AppColors.accent),
        const SizedBox(width: 8),
        Text(
          label,
          style: GoogleFonts.jetBrainsMono(
            color: AppColors.inkDim,
            fontSize: 11,
            letterSpacing: 2,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
