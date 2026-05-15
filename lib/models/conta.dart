class Conta {
  final String id;
  final String descricao;
  final double valorTotal;
  final DateTime data;

  Conta({
    required this.id,
    required this.descricao,
    required this.valorTotal,
    required this.data,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'descricao': descricao,
        'valor_total': valorTotal,
        'data': data.toIso8601String(),
      };

  factory Conta.fromMap(Map<String, Object?> m) => Conta(
        id: m['id'] as String,
        descricao: m['descricao'] as String,
        valorTotal: (m['valor_total'] as num).toDouble(),
        data: DateTime.parse(m['data'] as String),
      );
}
