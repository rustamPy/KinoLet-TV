# Downloads Vzor Tizen Installer for Windows and starts it:
#   irm https://raw.githubusercontent.com/rustamPy/Vzor-Samsung-TV/main/install.ps1 | iex
& {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue' # Windows PowerShell downloads many times slower with its bar
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $folder = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path
  $exe = Join-Path $folder 'Vzor-Tizen-Installer.exe'
  Write-Host 'Downloading Vzor Tizen Installer (about 50 MB)...'
  Invoke-WebRequest -UseBasicParsing 'https://github.com/rustamPy/Vzor-Samsung-TV/releases/latest/download/Vzor-Tizen-Installer-windows.exe' -OutFile $exe
  Start-Process $exe
  Write-Host "Done. The installer is open, and saved here: $exe"
}
