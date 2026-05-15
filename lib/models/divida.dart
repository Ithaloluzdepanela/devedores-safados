class Divida {
  final String id;
  final String contaId;
  final String pessoaId;
  final double valor;
  final bool pago;
  final DateTime? dataPagamento;

  Divida({
    required this.id,
    required this.contaId,
    required this.pessoaId,
    required this.valor,
    this.pago = false,
    this.dataPagamento,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'conta_id': contaId,
        'pessoa_id': pessoaId,
        'valor': valor,
        'pago': pago ? 1 : 0,
        'data_pagamento': dataPagamento?.toIso8601String(),
      };

  factory Divida.fromMap(Map<String, Object?> m) => Divida(
        id: m['id'] as String,
        contaId: m['conta_id'] as String,
        pessoaId: m['pessoa_id'] as String,
        valor: (m['valor'] as num).toDouble(),
        pago: (m['pago'] as int) == 1,
        dataPagamento: m['data_pagamento'] == null
            ? null
            : DateTime.parse(m['data_pagamento'] as String),
      );
}
