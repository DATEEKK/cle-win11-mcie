Add-Type @'
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class W {
  delegate bool P(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(P p, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, P p, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  static string C(IntPtr h){var s=new StringBuilder(256);GetClassName(h,s,256);return s.ToString();}
  static string T(IntPtr h){var s=new StringBuilder(256);GetWindowText(h,s,256);return s.ToString();}
  public static List<string> L(){var r=new List<string>();EnumWindows((h,l)=>{if(IsWindowVisible(h)&&C(h)=="CabinetWClass"){r.Add("== "+h+" "+T(h));EnumChildWindows(h,(c,m)=>{var k=C(c);r.Add("  "+c+" "+k+" «"+T(c)+"» style "+(GetWindowLong(c,-16)).ToString("X")+" actif "+IsWindowEnabled(c)+(k=="Button"?" coche "+SendMessage(c,0xF0,IntPtr.Zero,IntPtr.Zero):""));return true;},IntPtr.Zero);}return true;},IntPtr.Zero);return r;}
}
'@
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Get-Process explorer | ForEach-Object { $null }
Start-Process control.exe '/name Microsoft.ActionCenter'; Start-Sleep 5
$ae = [Windows.Automation.AutomationElement]
$f = $ae::RootElement.FindAll('Children', (New-Object Windows.Automation.PropertyCondition($ae::NameProperty, 'Sécurité et maintenance')))
"fenetres : $($f.Count)"
$l = $f[0].FindAll('Descendants', [Windows.Automation.Condition]::TrueCondition) | Where-Object { $_.Current.Name -like 'Modifier les param*maintenance*' } | Select-Object -First 1
"lien : $($l.Current.Name) $($l.Current.ControlType.ProgrammaticName)"
$m = $null; if ($l.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern, [ref]$m)) { $m.Invoke() }
Start-Sleep 5
[W]::L() | Where-Object { $_ -match '^==| Button ' }
'--- UIA brut'
$f = $ae::RootElement.FindAll('Children', (New-Object Windows.Automation.PropertyCondition($ae::ClassNameProperty, 'CabinetWClass')))
foreach ($w in $f) { "== $($w.Current.Name)"; $w.FindAll('Descendants', [Windows.Automation.Condition]::TrueCondition) | ForEach-Object { "$($_.Current.ControlType.ProgrammaticName) | $($_.Current.ClassName) | $($_.Current.Name) | $($_.Current.IsEnabled)" } | Select-Object -First 70 }
