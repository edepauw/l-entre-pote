# A host window for test runs: off screen, never activated, not in the taskbar. Godot runs
# inside it (--wid), so a test never takes the user's focus or mouse. Prints its handle,
# lives until the file named by $env:HOTE_FLAG disappears.
Add-Type -ReferencedAssemblies System.Windows.Forms,System.Drawing -TypeDefinition @"
using System; using System.Windows.Forms; using System.Runtime.InteropServices;
public class Hote : Form {
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  protected override bool ShowWithoutActivation { get { return true; } }
  protected override CreateParams CreateParams { get {
    var cp = base.CreateParams; cp.ExStyle |= 0x08000000 | 0x00000080; return cp; } }  // NOACTIVATE | TOOLWINDOW
  public Hote() { StartPosition = FormStartPosition.Manual; Location = new System.Drawing.Point(6000, 6000);
    ClientSize = new System.Drawing.Size(1600, 900); FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; }
}
"@
$f = New-Object Hote
$null = $f.Handle
[Hote]::ShowWindow($f.Handle, 4) | Out-Null   # SW_SHOWNOACTIVATE
[Console]::Out.WriteLine([int64]$f.Handle); [Console]::Out.Flush()
$t = New-Object System.Windows.Forms.Timer; $t.Interval = 300
$global:hf = $f
$t.add_Tick({ if (-not (Test-Path $env:HOTE_FLAG)) { $global:hf.Close() } })
$t.Start()
[System.Windows.Forms.Application]::Run($f)
