# Instalador de devedores-safados. Roda no PowerShell, um passo de cada vez, e para no primeiro erro.
# Uso:        .\instalar.cmd            (ou: powershell -ExecutionPolicy Bypass -File .\instalar.ps1)
# Só mostrar: .\instalar.cmd -Simular   (não instala, não pergunta e não grava nada)
# Chaves de API não ficam neste arquivo: são perguntadas aqui e gravadas só no .env local (fora do Git).
param([switch]$Simular)
$ErrorActionPreference = 'Stop'
$Raiz = $PSScriptRoot

function Write-Passo($texto) { Write-Host "`n== $texto" -ForegroundColor Cyan }

# Executa um comando externo e interrompe tudo se ele falhar.
function Invoke-Passo($descricao, [scriptblock]$comando) {
    Write-Passo $descricao
    if ($Simular) { Write-Host "   [simulação] $($comando.ToString().Trim())"; return }
    $global:LASTEXITCODE = 0
    & $comando
    if ($LASTEXITCODE -ne 0) { throw "Falhou: $descricao (código $LASTEXITCODE)" }
}

# Relê o PATH do Windows, para enxergar o que acabou de ser instalado.
function Update-PathSessao {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

# Acrescenta uma pasta ao PATH do usuário, só se ainda não estiver lá (sem setx, que corta o PATH).
function Add-PathUsuario($pasta) {
    if ($Simular) { Write-Host "   [simulação] adicionar ao PATH: $pasta"; return }
    $atual = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (($atual -split ';') -notcontains $pasta) {
        [Environment]::SetEnvironmentVariable('Path', ($atual.TrimEnd(';') + ';' + $pasta), 'User')
    }
    Update-PathSessao
}

# Instala pelo winget só se o comando ainda não existir.
function Install-Ferramenta($comando, $id) {
    Write-Passo "Ferramenta: $comando"
    if (Get-Command $comando -ErrorAction SilentlyContinue) { Write-Host "   já instalado"; return }
    if ($Simular) { Write-Host "   [simulação] winget install $id"; return }
    winget install --id $id -e --accept-source-agreements --accept-package-agreements
    if ($LASTEXITCODE -ne 0) { throw "winget não conseguiu instalar $id" }
    Update-PathSessao
}

# Pergunta um caminho, com o valor atual como padrão (Enter aceita).
function Read-Caminho($pergunta, $padrao) {
    if ($Simular) { Write-Host "   [simulação] perguntar: $pergunta [$padrao]"; return $padrao }
    $r = Read-Host "$pergunta [$padrao]"
    if ([string]::IsNullOrWhiteSpace($r)) { return $padrao }
    return $r.Trim('" ')
}

# Completa o arquivo .env: mantém o que já tem valor e pergunta só o que falta.
function Set-ArquivoEnv($arquivo, $chaves) {
    Write-Passo "Chaves e configurações: $arquivo"
    $destino = Join-Path $Raiz $arquivo
    $linhas = @()
    if (Test-Path $destino) { $linhas = @(Get-Content $destino -Encoding UTF8) }
    foreach ($chave in $chaves) {
        if ($linhas | Where-Object { $_ -match "^$chave=.+" }) { Write-Host "   $chave já preenchida"; continue }
        if ($Simular) { Write-Host "   [simulação] perguntar $chave"; continue }
        if ($chave -match 'KEY|SECRET|TOKEN|SENHA|PASSWORD') {
            $seguro = Read-Host "   $chave (Enter pula)" -AsSecureString
            $valor = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($seguro))
        } else { $valor = Read-Host "   $chave (Enter pula)" }
        if ($valor) {
            $linhas = @($linhas | Where-Object { $_ -notmatch "^$chave=" }) + "$chave=$valor"
        }
    }
    if (-not $Simular -and $linhas.Count) { [IO.File]::WriteAllLines($destino, [string[]]$linhas) }
}

# Dependências Node: usa npm ci quando há package-lock.json.
function Install-Node($pasta) {
    $dir = Join-Path $Raiz $pasta
    Invoke-Passo "Pacotes Node em $dir" {
        Push-Location $dir
        try { if (Test-Path 'package-lock.json') { npm ci } else { npm install } } finally { Pop-Location }
    }
}

# Ambiente Python próprio (.venv) com os pacotes do requirements. Recria se estiver quebrado.
function Install-Python($pasta, $requisitos, $nomeVenv = '.venv', $versao = '3.14') {
    $dir = Join-Path $Raiz $pasta
    $venv = Join-Path $dir $nomeVenv
    $py = Join-Path $venv 'Scripts\python.exe'
    $ok = $false
    if (Test-Path $py) { try { & $py -c 'pass' 2>$null; $ok = ($LASTEXITCODE -eq 0) } catch { $ok = $false } }
    if (-not $ok) { Invoke-Passo "Criar ambiente Python em $venv" { py "-$versao" -m venv --clear $venv } }
    foreach ($r in $requisitos) {
        Invoke-Passo "Pacotes Python: $r" { Push-Location $dir; try { & $py -m pip install -r $r } finally { Pop-Location } }
    }
}

# Flutter não está no winget: procura o SDK e, se não houver, clona do repositório oficial.
function Install-Flutter {
    Install-Ferramenta git Git.Git
    Write-Passo 'Flutter SDK'
    $achado = Get-Command flutter -ErrorAction SilentlyContinue
    if ($achado) { Write-Host "   já no PATH: $($achado.Source)"; return }
    $sdk = Read-Caminho '   Pasta do Flutter SDK' 'C:\src\flutter'
    if (-not (Test-Path (Join-Path $sdk 'bin\flutter.bat'))) {
        Invoke-Passo "Baixar o Flutter em $sdk" { git clone -b stable https://github.com/flutter/flutter.git $sdk }
    }
    Add-PathUsuario (Join-Path $sdk 'bin')
}

# Compilador C++ exigido por apps Windows do Flutter e do Tauri.
function Install-CompiladorCpp {
    Write-Passo 'Compilador C++ (Visual Studio Build Tools)'
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if ((Test-Path $vswhere) -and (& $vswhere -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)) {
        Write-Host '   já instalado'; return
    }
    Invoke-Passo 'Instalar Build Tools com C++' {
        winget install --id Microsoft.VisualStudio.2022.BuildTools -e --accept-source-agreements --accept-package-agreements --override "--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
    }
}

Install-Flutter
Install-CompiladorCpp
Invoke-Passo 'Pacotes Flutter' { Push-Location (Join-Path $Raiz '.'); try { flutter pub get } finally { Pop-Location } }

Write-Host "`nPronto: devedores-safados." -ForegroundColor Green
