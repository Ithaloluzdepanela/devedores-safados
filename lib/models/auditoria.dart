/// Tipos de evento registrados na trilha de auditoria.
enum TipoEvento {
  contaLancada,
  dividaAvulsaLancada,
  pagamentoParcial,
  dividaQuitada,
  abatimento,
  pagamentoDesfeito,
  valorEditado,
  dividaExcluida,
  pessoaAdicionada,
  pessoaRemovida,
  eventoDesfeito,
}

extension TipoEventoLabel on TipoEvento {
  String get label {
    switch (this) {
      case TipoEvento.contaLancada:
        return 'CONTA LANÇADA';
      case TipoEvento.dividaAvulsaLancada:
        return 'DÍVIDA LANÇADA';
      case TipoEvento.pagamentoParcial:
        return 'PAGAMENTO';
      case TipoEvento.dividaQuitada:
        return 'QUITAÇÃO';
      case TipoEvento.abatimento:
        return 'ABATIMENTO';
      case TipoEvento.pagamentoDesfeito:
        return 'PAGAMENTO DESFEITO';
      case TipoEvento.valorEditado:
        return 'VALOR EDITADO';
      case TipoEvento.dividaExcluida:
        return 'DÍVIDA EXCLUÍDA';
      case TipoEvento.pessoaAdicionada:
        return 'PESSOA ADICIONADA';
      case TipoEvento.pessoaRemovida:
        return 'PESSOA REMOVIDA';
      case TipoEvento.eventoDesfeito:
        return 'DESFEITO';
    }
  }

  /// true para eventos que entraram dinheiro/dívida (lado "dado"),
  /// false para eventos que tiraram dívida (lado "pago").
  bool get ehEntrada {
    switch (this) {
      case TipoEvento.contaLancada:
      case TipoEvento.dividaAvulsaLancada:
      case TipoEvento.pessoaAdicionada:
        return true;
      default:
        return false;
    }
  }

  /// Eventos cujo efeito em `valor_pago`/`pago` das dívidas afetadas foi
  /// capturado num snapshot e por isso pode ser revertido com um clique
  /// a partir da tela de auditoria.
  bool get reversivel {
    switch (this) {
      case TipoEvento.pagamentoParcial:
      case TipoEvento.dividaQuitada:
      case TipoEvento.abatimento:
        return true;
      default:
        return false;
    }
  }
}

class EventoAuditoria {
  final String id;
  final String tipo;
  final String? pessoaNome;
  final String descricao;
  final double? valor;
  final DateTime dataHora;
  final bool desfeito;
  final bool temSnapshot;

  EventoAuditoria({
    required this.id,
    required this.tipo,
    this.pessoaNome,
    required this.descricao,
    this.valor,
    required this.dataHora,
    this.desfeito = false,
    this.temSnapshot = false,
  });

  TipoEvento get tipoEvento =>
      TipoEvento.values.firstWhere((t) => t.name == tipo);

  /// Pode ser desfeito agora: é de um tipo reversível, ainda não foi
  /// desfeito, e tem snapshot gravado (eventos antigos, de antes dessa
  /// funcionalidade existir, não têm snapshot e por isso não são
  /// reversíveis).
  bool get podeDesfazer => tipoEvento.reversivel && !desfeito && temSnapshot;

  Map<String, Object?> toMap() => {
        'id': id,
        'tipo': tipo,
        'pessoa_nome': pessoaNome,
        'descricao': descricao,
        'valor': valor,
        'data_hora': dataHora.toIso8601String(),
        'desfeito': desfeito ? 1 : 0,
      };

  factory EventoAuditoria.fromMap(Map<String, Object?> m) => EventoAuditoria(
        id: m['id'] as String,
        tipo: m['tipo'] as String,
        pessoaNome: m['pessoa_nome'] as String?,
        descricao: m['descricao'] as String,
        valor: m['valor'] == null ? null : (m['valor'] as num).toDouble(),
        dataHora: DateTime.parse(m['data_hora'] as String),
        desfeito: (m['desfeito'] as int? ?? 0) == 1,
        temSnapshot: (m['tem_snapshot'] as int? ?? 0) > 0,
      );
}
