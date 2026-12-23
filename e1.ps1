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
Start-Process control.exe '/name Microsoft.ActionCenter /page pageSettings'
Start-Sleep 6
[W]::L()
