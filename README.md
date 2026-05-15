# Devedores Safados

> Nenhuma dívida será perdoada.

App desktop para Windows que controla dívidas pessoais entre você e outras pessoas.
Lança contas, divide entre os participantes, acompanha quem deve quanto e dá baixa
nos pagamentos (totais ou parciais). Tudo offline, com banco SQLite local.

Construído em Flutter com tema brutalist preto + amarelo hazard (#FFDD00).

---

## Para usar (usuários finais)

Baixe o instalador mais recente em [Releases](../../releases) e execute. Wizard
em português, sem UAC, instala em `%LOCALAPPDATA%\Programs\DevedoresSafados`.

Dados ficam em `%APPDATA%\devedores_safados\app.db`.

---

## Para desenvolver

### Requisitos

- [Flutter SDK](https://docs.flutter.dev/get-started/install/windows) (testado em 3.41.9)
- Visual Studio 2022 com workload **Desktop development with C++**
- Windows 10/11 x64

### Rodar em modo dev

```powershell
flutter pub get
flutter run -d windows
```

### Build release

```powershell
flutter build windows --release
```

Saída em `build\windows\x64\runner\Release\`.

### Gerar instalador

Requer [Inno Setup 6](https://jrsoftware.org/isdl.php). Após o build release:

```powershell
cd installer
& "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe" setup.iss
```

Saída em `installer\output\devedores-safados-setup-vX.Y.Z.exe`.

---

## Arquitetura

```
lib/
  models/              # Pessoa, Conta, Divida
  db/                  # DatabaseHelper (SQLite via sqflite_common_ffi)
  screens/             # Home, LançarConta, PessoaHistorico, HistoricoGeral
  theme.dart           # Tokens de cor, tipografia, ThemeData
  main.dart
assets/
  logo.png             # Logo (fonte do .ico via flutter_launcher_icons)
windows/runner/        # Bootstrap C++ do Flutter desktop
installer/
  setup.iss            # Script Inno Setup
```

### Banco

SQLite local em `%APPDATA%\devedores_safados\app.db`. Schema versionado com
migrations automáticas no `DatabaseHelper`.

Tabelas:

- `pessoas` (id, nome)
- `contas` (id, descricao, valor_total, data)
- `dividas` (id, conta_id, pessoa_id, valor, valor_pago, pago, data_pagamento)

Saldo de cada pessoa é calculado em tempo de query somando `valor - valor_pago`
das dívidas em aberto.

---

## Funcionalidades

- Cadastrar, editar e remover pessoas
- Lançar conta com divisão entre N pessoas (igual automática ou manual)
- Campo "Eu também divido": sua parte entra no rateio sem virar dívida
- Histórico individual por pessoa
- Histórico geral com totais pago/pendente
- Editar valor de dívida individual (com cap automático ao já pago)
- Editar descrição de conta
- Pagamento total ou parcial, com desfazer
- Exportar tudo para CSV

---

## Licença

Uso pessoal. Criado por [Santana DEV](https://github.com/Ithaloluzdepanela).
