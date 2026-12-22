# Diagnostic : reponse du service d'Adobe et miroirs de LibreOffice
$ProgressPreference = 'SilentlyContinue'
$h = @{ 'x-api-key' = 'dc-get-adobereader-cdn' }
foreach ($q in 'lang=fr&site=enterprise&os=Windows%2011&country=FR&nativeOs=Windows%2010&api_key=dc-get-adobereader-cdn',
  'lang=fr&site=enterprise&os=Windows%2011&api_key=dc-get-adobereader-cdn', 'lang=fr&site=enterprise&os=Windows%2010&country=FR&nativeOs=Windows%2010&api_key=dc-get-adobereader-cdn',
  'lang=fr&site=enterprise&os=Windows%2011&country=US&nativeOs=Windows%2010&api_key=dc-get-adobereader-cdn', 'lang=fr&site=otherversions&os=Windows%2011&country=FR&api_key=dc-get-adobereader-cdn', 'lang=en&site=enterprise&os=Windows%2011&country=FR&nativeOs=Windows%2010&api_key=dc-get-adobereader-cdn') {
  "=== $q"
  try { $r = Invoke-WebRequest "https://rdc.adobe.io/reader/products?$q" -Headers $h -UseBasicParsing -TimeoutSec 60; "$($r.StatusCode)"; $r.Content.Substring(0, [Math]::Min(1500, $r.Content.Length)) } catch { "erreur : $_" }
}
'=== winget'; winget.exe show --id Adobe.Acrobat.Reader.64-bit --exact --source winget --accept-source-agreements --disable-interactivity 2>&1 | Out-String
'=== LibreOffice'
$racine = 'https://download.documentfoundation.org/libreoffice/stable/'
$v = [regex]::Matches((Invoke-WebRequest $racine -UseBasicParsing -TimeoutSec 60).Content, 'href="(\d+(?:\.\d+)+)/"') | ForEach-Object { [version]$_.Groups[1].Value } | Sort-Object -Descending | Select-Object -First 1
$u = "$racine$v/win/x86_64/LibreOffice_${v}_Win_x86-64.msi"; $u
1..6 | ForEach-Object { curl.exe -sSL -r 0-20000000 --max-time 25 -o NUL -w '%{http_code} %{url_effective} %{speed_download} %{time_total}\n' $u }
exit 0
