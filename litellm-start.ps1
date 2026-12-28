<#
  Arranca/para/estado LiteLLM local (puerto 4000), en paralelo a FreeLLMAPI (3002).
  Uso:
    powershell -ExecutionPolicy Bypass -File .\litellm-start.ps1          # arrancar si hace falta
    powershell -ExecutionPolicy Bypass -File .\litellm-start.ps1 -Stop    # parar
    powershell -ExecutionPolicy Bypass -File .\litellm-start.ps1 -Status  # estado + modelos
#>
param([switch]$Stop, [switch]$Status)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot

$pidFile = Join-Path $PSScriptRoot 'litellm.pid'
$shimPidFile = Join-Path $PSScriptRoot 'kilo-shim.pid'
$shimScript = Join-Path $PSScriptRoot 'kilo-shim.py'
$exe     = Join-Path $PSScriptRoot '.venv\Scripts\litellm.exe'
$py      = Join-Path $PSScriptRoot '.venv\Scripts\python.exe'
$cfg     = Join-Path $PSScriptRoot 'config.yaml'
$keysFile = Join-Path $PSScriptRoot '.env.keys'
$url     = 'http://127.0.0.1:4000/v1/models'

# Cargar claves (archivo local, nunca se imprimen)
if (Test-Path $keysFile) {
    Get-Content $keysFile | ForEach-Object {
        if ($_ -match '^\s*([^#=]+)=(.*)$') { Set-Item -Path "Env:$($matches[1].Trim())" -Value $matches[2].Trim() }
    }
}

function Test-LiteLLM {
    try {
        $h = @{}
        if ($env:LITELLM_MASTER_KEY) { $h['Authorization'] = "Bearer $env:LITELLM_MASTER_KEY" }
        return Invoke-WebRequest $url -Headers $h -UseBasicParsing -TimeoutSec 8
    } catch { return $null }
}

if ($Stop) {
    if (Test-Path $pidFile) {
        $old = Get-Content $pidFile -ErrorAction SilentlyContinue
        if ($old) { Stop-Process -Id ([int]$old) -Force -ErrorAction SilentlyContinue; Write-Host "Parado PID $old" }
        Remove-Item $pidFile -ErrorAction SilentlyContinue
    }
    $c = (Get-NetTCPConnection -LocalPort 4000 -State Listen -ErrorAction SilentlyContinue).OwningProcess
    if ($c) { Stop-Process -Id $c -Force -ErrorAction SilentlyContinue; Write-Host "Parado proceso huerfano PID $c en :4000" }
    if (Test-Path $shimPidFile) {
        $old2 = Get-Content $shimPidFile -ErrorAction SilentlyContinue
        if ($old2) { Stop-Process -Id ([int]$old2) -Force -ErrorAction SilentlyContinue; Write-Host "Parado shim Kilo PID $old2" }
        Remove-Item $shimPidFile -ErrorAction SilentlyContinue
    }
    $c2 = (Get-NetTCPConnection -LocalPort 4001 -State Listen -ErrorAction SilentlyContinue).OwningProcess
    if ($c2) { Stop-Process -Id $c2 -Force -ErrorAction SilentlyContinue; Write-Host "Parado shim huerfano PID $c2 en :4001" }
    return
}

$resp = Test-LiteLLM
if ($resp) {
    Write-Host "LiteLLM YA responde en :4000 (HTTP $($resp.StatusCode))"
    if ($Status) { Write-Host ($resp.Content.Substring(0, [Math]::Min(600, $resp.Content.Length))) }
    return
}
if ($Status) { Write-Host 'LiteLLM NO responde en :4000'; return }

if (-not (Test-Path $exe) -and -not (Test-Path $py)) { Write-Host 'Falta el venv: ejecuta uv venv .venv --python 3.12 y uv pip install litellm[proxy]'; exit 1 }

# Shim Kilo keyless (:4001): arrancar primero si no escucha
$shimOn = Get-NetTCPConnection -LocalPort 4001 -State Listen -ErrorAction SilentlyContinue
if (-not $shimOn -and (Test-Path $shimScript) -and (Test-Path $py)) {
    $sp = Start-Process -FilePath $py -ArgumentList "`"$shimScript`"" -WorkingDirectory $PSScriptRoot `
            -RedirectStandardOutput (Join-Path $PSScriptRoot 'kilo-shim.log') `
            -RedirectStandardError  (Join-Path $PSScriptRoot 'kilo-shim.err.log') `
            -WindowStyle Hidden -PassThru
    $sp.Id | Out-File $shimPidFile -Encoding ascii
    Write-Host "Shim Kilo :4001 PID $($sp.Id)"
    Start-Sleep -Seconds 1
}

Write-Host 'Arrancando LiteLLM en :4000 ...'
if (Test-Path $exe) {
    $p = Start-Process -FilePath $exe -ArgumentList "--config `"$cfg`" --host 127.0.0.1 --port 4000" `
            -WorkingDirectory $PSScriptRoot `
            -RedirectStandardOutput (Join-Path $PSScriptRoot 'litellm.log') `
            -RedirectStandardError  (Join-Path $PSScriptRoot 'litellm.err.log') `
            -WindowStyle Hidden -PassThru
} else {
    $p = Start-Process -FilePath $py -ArgumentList "-m litellm --config `"$cfg`" --host 127.0.0.1 --port 4000" `
            -WorkingDirectory $PSScriptRoot `
            -RedirectStandardOutput (Join-Path $PSScriptRoot 'litellm.log') `
            -RedirectStandardError  (Join-Path $PSScriptRoot 'litellm.err.log') `
            -WindowStyle Hidden -PassThru
}
$p.Id | Out-File $pidFile -Encoding ascii
Write-Host "PID $($p.Id) guardado en litellm.pid"

for ($i=1; $i -le 30; $i++) {
    Start-Sleep -Seconds 1
    if ($p.HasExited) { Write-Host "El proceso termino con codigo $($p.ExitCode). Revisa litellm.err.log"; exit 1 }
    $resp = Test-LiteLLM
    if ($resp) { Write-Host "OK: LiteLLM responde en :4000 tras ${i}s (HTTP $($resp.StatusCode))"; return }
}
Write-Host 'Aun no responde tras 30s. Revisa litellm.err.log / litellm.log'
