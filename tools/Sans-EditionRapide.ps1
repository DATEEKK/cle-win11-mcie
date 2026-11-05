# Desactive le mode "Edition rapide" de la fenetre noire : sinon un simple clic dedans lance une
# selection de texte (titre "Selection ...") et Windows met le script en pause jusqu'a Echap.
Add-Type -Namespace Mcie -Name Console -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int n);
[DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr h, out uint m);
[DllImport("kernel32.dll")] public static extern bool SetConsoleMode(IntPtr h, uint m);
'@
$h = [Mcie.Console]::GetStdHandle(-10)   # entree de la console
$m = 0
if ([Mcie.Console]::GetConsoleMode($h, [ref]$m)) {
    [void][Mcie.Console]::SetConsoleMode($h, ($m -band (-bnot 0x40)) -bor 0x80)   # sans QUICK_EDIT, avec EXTENDED_FLAGS
}
