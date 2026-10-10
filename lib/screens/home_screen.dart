import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../db/database_helper.dart';
import '../models/pessoa.dart';
import '../theme.dart';
import 'auditoria_screen.dart';
import 'historico_geral_screen.dart';
import 'lancar_conta_screen.dart';
import 'pessoa_historico_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  late Future<List<Pessoa>> _pessoas;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  void _carregar() {
    setState(() {
      _pessoas = DatabaseHelper.instance.listarPessoasComSaldo();
    });
  }

  Future<void> _abrirDialogNovaPessoa() async {
    final controller = TextEditingController();
    final nome = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('NOVA PESSOA', style: GoogleFonts.anton(letterSpacing: 2)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'NOME'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCELAR')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('SALVAR'),
          ),
        ],
      ),
    );
    if (nome != null && nome.isNotEmpty) {
      await DatabaseHelper.instance.inserirPessoa(
        Pessoa(id: const Uuid().v4(), nome: nome),
      );
      _carregar();
    }
  }

  Future<void> _confirmarDeletar(Pessoa p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('REMOVER ${p.nome.toUpperCase()}?',
            style: GoogleFonts.anton(letterSpacing: 2)),
        content: const Text('APAGA A PESSOA E TODAS AS DÍVIDAS DELA.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCELAR')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: AppColors.ink,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('REMOVER'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await DatabaseHelper.instance.deletarPessoa(p.id);
      _carregar();
    }
  }

  Future<void> _editarNome(Pessoa p) async {
    final controller = TextEditingController(text: p.nome);
    final novo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('EDITAR NOME', style: GoogleFonts.anton(letterSpacing: 2)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'NOME'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCELAR')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('SALVAR'),
          ),
        ],
      ),
    );
    if (novo != null && novo.isNotEmpty && novo != p.nome) {
      await DatabaseHelper.instance.atualizarPessoa(p.id, novo);
      _carregar();
    }
  }

  Future<void> _confirmarQuitar(Pessoa p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('QUITAR DÍVIDAS DE ${p.nome.toUpperCase()}?',
            style: GoogleFonts.anton(letterSpacing: 2)),
        content: Text(
          'Marca todas as dívidas em aberto (${_moeda.format(p.saldoTotal)}) como pagas.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCELAR')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('QUITAR TUDO'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await DatabaseHelper.instance.quitarTodasDividasDaPessoa(p.id);
      _carregar();
    }
  }

  Future<void> _abrirHistorico(Pessoa p) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PessoaHistoricoScreen(pessoa: p)),
    );
    _carregar();
  }

  Future<void> _abrirLancarConta() async {
    final criou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const LancarContaScreen()),
    );
    if (criou == true) _carregar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset(
              'assets/logo.png',
              height: 32,
              filterQuality: FilterQuality.medium,
            ),
            const SizedBox(width: 12),
            Text(
              'DEVEDORES SAFADOS',
              style: GoogleFonts.anton(
                color: AppColors.ink,
                letterSpacing: 3,
                fontSize: 22,
              ),
            ),
            const SizedBox(width: 16),
            Container(width: 1, height: 20, color: AppColors.border),
            const SizedBox(width: 16),
            Flexible(
              child: Text(
                'NENHUMA DÍVIDA SERÁ PERDOADA',
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.jetBrainsMono(
                  color: AppColors.inkDim,
                  fontSize: 11,
                  letterSpacing: 2.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'HISTÓRICO',
            onPressed: () async {
              await Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const HistoricoGeralScreen()));
              _carregar();
            },
          ),
          IconButton(
            icon: const Icon(Icons.fact_check_outlined),
            tooltip: 'AUDITORIA',
            onPressed: () async {
              await Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AuditoriaScreen()));
              _carregar();
            },
          ),
          IconButton(
            icon: const Icon(Icons.person_add),
            tooltip: 'NOVA PESSOA',
            onPressed: _abrirDialogNovaPessoa,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: FutureBuilder<List<Pessoa>>(
        future: _pessoas,
        builder: (ctx, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final lista = snap.data!;
          if (lista.isEmpty) return const _EmptyState();
          final totalDevendo = lista.fold<double>(0, (s, p) => s + p.saldoTotal);
          return Column(
            children: [
              _Totalizador(total: totalDevendo, qtd: lista.length),
              const HazardStripes(),
              Expanded(
                child: ListView.builder(
                  itemCount: lista.length,
                  itemBuilder: (ctx, i) => _PessoaTile(
                    pessoa: lista[i],
                    moeda: _moeda,
                    onTap: () => _abrirHistorico(lista[i]),
                    onEdit: () => _editarNome(lista[i]),
                    onDelete: () => _confirmarDeletar(lista[i]),
                    onQuitar: () => _confirmarQuitar(lista[i]),
                  ),
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirLancarConta,
        icon: const Icon(Icons.add, size: 20),
        label: const Text('LANÇAR CONTA'),
      ),
      bottomNavigationBar: const _Footer(),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.bg,
        border: Border(top: BorderSide(color: AppColors.border, width: 1)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'CRIADO POR ',
            style: GoogleFonts.jetBrainsMono(
              color: AppColors.inkDim,
              fontSize: 10,
              letterSpacing: 2.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            color: AppColors.accent,
            child: Text(
              'SANTANA DEV',
              style: GoogleFonts.anton(
                color: AppColors.accentInk,
                fontSize: 11,
                letterSpacing: 2.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Totalizador extends StatelessWidget {
  final double total;
  final int qtd;
  const _Totalizador({required this.total, required this.qtd});

  @override
  Widget build(BuildContext context) {
    final moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      color: AppColors.bg,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOTAL A RECEBER',
                  style: GoogleFonts.jetBrainsMono(
                    color: AppColors.inkDim,
                    fontSize: 11,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  moeda.format(total),
                  style: GoogleFonts.jetBrainsMono(
                    color: total > 0 ? AppColors.accent : AppColors.ink,
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border, width: 1.5),
              color: AppColors.surface,
            ),
            child: Text(
              '$qtd ${qtd == 1 ? "PESSOA" : "PESSOAS"}',
              style: GoogleFonts.jetBrainsMono(
                color: AppColors.inkDim,
                fontSize: 10,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PessoaTile extends StatelessWidget {
  final Pessoa pessoa;
  final NumberFormat moeda;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onQuitar;
  const _PessoaTile({
    required this.pessoa,
    required this.moeda,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    required this.onQuitar,
  });

  @override
  Widget build(BuildContext context) {
    final devendo = pessoa.saldoTotal > 0;
    return InkWell(
      onTap: onTap,
      hoverColor: AppColors.surfaceAlt,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(
                width: 6,
                color: devendo ? AppColors.accent : AppColors.border,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 12, 18),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pessoa.nome.toUpperCase(),
                              style: GoogleFonts.anton(
                                color: AppColors.ink,
                                fontSize: 22,
                                letterSpacing: 2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              devendo
                                  ? 'DEVE • ${moeda.format(pessoa.saldoTotal)}'
                                  : 'EM DIA',
                              style: GoogleFonts.jetBrainsMono(
                                color: devendo ? AppColors.accent : AppColors.inkDim,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (devendo)
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: Text(
                            moeda.format(pessoa.saldoTotal),
                            style: GoogleFonts.jetBrainsMono(
                              color: AppColors.accent,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                      if (devendo)
                        IconButton(
                          icon: const Icon(Icons.check_circle_outline,
                              color: AppColors.accent, size: 20),
                          tooltip: 'QUITAR DÍVIDAS',
                          onPressed: onQuitar,
                        ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, color: AppColors.accent, size: 18),
                        tooltip: 'EDITAR NOME',
                        onPressed: onEdit,
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: AppColors.inkDim, size: 20),
                        tooltip: 'REMOVER',
                        onPressed: onDelete,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: const BoxDecoration(
              border: Border.fromBorderSide(
                BorderSide(color: AppColors.accent, width: 2),
              ),
            ),
            child: Text(
              'SEM DEVEDORES',
              style: GoogleFonts.anton(
                color: AppColors.accent,
                letterSpacing: 4,
                fontSize: 28,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'ADICIONE PESSOAS NO ÍCONE ACIMA',
            style: GoogleFonts.jetBrainsMono(
              color: AppColors.inkDim,
              fontSize: 11,
              letterSpacing: 2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
