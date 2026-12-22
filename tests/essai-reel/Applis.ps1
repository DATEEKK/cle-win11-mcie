# Diagnostic : adresses de l'installeur d'Adobe Reader 64 bits
$n = '2600322210'
foreach ($h in 'ardownload2', 'ardownload3') { foreach ($f in "AcroRdrDCx64${n}_fr_FR.exe", "AcroRdrDCx64${n}_MUI.exe") {
  curl.exe -sSL --head --max-time 25 -o NUL -w "%{http_code} %{content_type} %{size_download} $h $f`n" "https://$h.adobe.com/pub/adobe/acrobat/win/AcrobatDC/$n/$f"
  curl.exe -sSL --head --max-time 25 "https://$h.adobe.com/pub/adobe/acrobat/win/AcrobatDC/$n/$f" | Select-String 'Content-Length|Last-Modified' | Out-String } }
exit 0
