class Pessoa {
  final String id;
  final String nome;
  final double saldoTotal;

  Pessoa({required this.id, required this.nome, this.saldoTotal = 0});

  Map<String, Object?> toMap() => {'id': id, 'nome': nome};

  factory Pessoa.fromMap(Map<String, Object?> m, {double saldo = 0}) =>
      Pessoa(id: m['id'] as String, nome: m['nome'] as String, saldoTotal: saldo);
}
