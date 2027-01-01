# Downloads Kinolet Installer for Windows and starts it:
#   irm https://raw.githubusercontent.com/rustamPy/Vzor-Samsung-TV/main/install.ps1 | iex
& {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue' # Windows PowerShell downloads many times slower with its bar
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $folder = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path
  $exe = Join-Path $folder 'Kinolet-Installer.exe'
  Write-Host 'Downloading Kinolet Installer (about 50 MB)...'
  $files = 'https://github.com/rustamPy/Vzor-Samsung-TV/releases/latest/download'
  # Releases up to 1.0.7 have the file under the app's earlier name.
  try { Invoke-WebRequest -UseBasicParsing "$files/Kinolet-windows.exe" -OutFile $exe }
  catch { Invoke-WebRequest -UseBasicParsing "$files/Vzor-Tizen-windows.exe" -OutFile $exe }
  Start-Process $exe
  Write-Host "Done. The installer is open, and saved here: $exe"
}
