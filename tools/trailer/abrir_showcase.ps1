# abrir_showcase.ps1 — Abre el Showcase 3D Interactivo + Modo Video 9:16 (Quito) en el navegador
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$py = "C:\Program Files\Blender Foundation\Blender 5.3\5.3\python\bin\python.exe"
$port = 8765

Write-Host "Iniciando servidor local del Showcase 3D en http://127.0.0.1:$port ..." -ForegroundColor Yellow
Start-Process "http://127.0.0.1:$port/index.html"
& $py -m http.server $port --directory $dir
