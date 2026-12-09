$ErrorActionPreference = "Stop"

$mainPath = Join-Path $PWD "windows/runner/main.cpp"
if (-not (Test-Path $mainPath)) {
  throw "Flutter Windows runner main.cpp was not generated."
}

$source = Get-Content $mainPath -Raw
if ($source.Contains("AttachMidnightRavenToDesktop")) {
  Write-Host "Desktop wallpaper integration is already installed."
  exit 0
}

$helper = @'
#include <windows.h>

static BOOL CALLBACK FindRavenWorkerW(HWND top, LPARAM result) {
  HWND shellView = FindWindowExW(top, nullptr, L"SHELLDLL_DefView", nullptr);
  if (shellView != nullptr) {
    HWND worker = FindWindowExW(nullptr, top, L"WorkerW", nullptr);
    if (worker != nullptr) {
      *reinterpret_cast<HWND*>(result) = worker;
      return FALSE;
    }
  }
  return TRUE;
}

static void AttachMidnightRavenToDesktop(HWND window) {
  HWND progman = FindWindowW(L"Progman", nullptr);
  DWORD_PTR messageResult = 0;
  if (progman != nullptr) {
    SendMessageTimeoutW(progman, 0x052C, 0, 0, SMTO_NORMAL, 1000, &messageResult);
  }

  HWND worker = nullptr;
  EnumWindows(FindRavenWorkerW, reinterpret_cast<LPARAM>(&worker));
  if (worker == nullptr) {
    worker = progman;
  }
  if (worker == nullptr || window == nullptr) {
    return;
  }

  SetParent(window, worker);
  LONG_PTR style = GetWindowLongPtrW(window, GWL_STYLE);
  style &= ~(WS_CAPTION | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX |
             WS_SYSMENU | WS_POPUP);
  style |= WS_CHILD | WS_VISIBLE;
  SetWindowLongPtrW(window, GWL_STYLE, style);

  LONG_PTR exStyle = GetWindowLongPtrW(window, GWL_EXSTYLE);
  exStyle &= ~WS_EX_APPWINDOW;
  exStyle |= WS_EX_TOOLWINDOW;
  SetWindowLongPtrW(window, GWL_EXSTYLE, exStyle);

  // Child-window coordinates are relative to WorkerW, not the virtual desktop.
  const int width = GetSystemMetrics(SM_CXVIRTUALSCREEN);
  const int height = GetSystemMetrics(SM_CYVIRTUALSCREEN);
  SetWindowPos(window, HWND_BOTTOM, 0, 0, width, height,
               SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW);
  ShowWindow(window, SW_SHOWNA);
  OutputDebugStringW(L"Midnight Raven attached to desktop host.\n");
}
'@

$includeMarker = "#ifndef NOMINMAX`r`n#define NOMINMAX`r`n#endif`r`n#include <windows.h>"
if (-not $source.Contains($includeMarker)) {
  $firstInclude = [regex]::Match($source, '(?m)^#include[^\r\n]*')
  if (-not $firstInclude.Success) {
    throw "Could not find the include section in windows/runner/main.cpp."
  }
  $source = $source.Insert($firstInclude.Index, $includeMarker + [Environment]::NewLine)
}

$mainMarker = [regex]::Match($source, '(?m)^(int|wWinMain|int WINAPI|int APIENTRY)[^\r\n]*')
if (-not $mainMarker.Success) {
  $mainMarker = [regex]::Match($source, '(?m)^int\s+main\s*\(')
}
if (-not $mainMarker.Success) {
  throw "Could not locate the Windows runner entry point."
}
$source = $source.Insert($mainMarker.Index, $helper + [Environment]::NewLine)

$attachMarker = "window.SetQuitOnClose(true);"
if (-not $source.Contains($attachMarker)) {
  throw "Could not locate window.SetQuitOnClose(true) in the generated runner."
}
$source = $source.Replace($attachMarker, $attachMarker + [Environment]::NewLine + "  AttachMidnightRavenToDesktop(window.GetHandle());")
$source = $source.Replace("  AttachMidnightRavenToDesktop(window.GetHandle());", "  AttachMidnightRavenToDesktop(window.GetHandle());" + [Environment]::NewLine + "  const HWND ravenWindow = window.GetHandle();" + [Environment]::NewLine + "  RegisterHotKey(ravenWindow, 1, MOD_CONTROL | MOD_ALT, 'Q');" + [Environment]::NewLine + "  RegisterHotKey(ravenWindow, 2, MOD_CONTROL | MOD_ALT, 'H');")

$messageLoop = [regex]::Match($source, '(?m)^([ ]*)while\s*\(\s*::GetMessage\(&msg,\s*nullptr,\s*0,\s*0\)\s*\)\s*\{')
if ($messageLoop.Success) {
  $indent = $messageLoop.Groups[1].Value + "  "
  $hotkeyHandler = @"
$($indent)if (msg.message == WM_HOTKEY) {
$($indent)  if (msg.wParam == 1) {
$($indent)    ::PostQuitMessage(0);
$($indent)    continue;
$($indent)  }
$($indent)  if (msg.wParam == 2) {
$($indent)    ::ShowWindow(ravenWindow, ::IsWindowVisible(ravenWindow) ? SW_HIDE : SW_SHOWNA);
$($indent)    continue;
$($indent)  }
$($indent)}
"@
  $source = $source.Insert($messageLoop.Index + $messageLoop.Length, [Environment]::NewLine + $hotkeyHandler)
} else {
  throw "Could not locate the Windows message loop for wallpaper keyboard shortcuts."
}
$source = $source.Replace("  return EXIT_SUCCESS;", "  ::UnregisterHotKey(ravenWindow, 1);" + [Environment]::NewLine + "  ::UnregisterHotKey(ravenWindow, 2);" + [Environment]::NewLine + "  return EXIT_SUCCESS;")


# Generate a custom raven .ico into the Windows runner's existing resource path.
Add-Type -AssemblyName System.Drawing
$ravenIconSource = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
public static class MidnightRavenIcon {
  public static void Create(string path) {
    using (Bitmap b = new Bitmap(256, 256, PixelFormat.Format32bppArgb))
    using (Graphics g = Graphics.FromImage(b)) {
      g.SmoothingMode = SmoothingMode.AntiAlias;
      g.Clear(Color.Transparent);
      using (GraphicsPath disk = new GraphicsPath()) {
        disk.AddEllipse(4, 4, 248, 248);
        using (PathGradientBrush bg = new PathGradientBrush(disk)) {
          bg.CenterColor = Color.FromArgb(54, 77, 108);
          bg.SurroundColors = new Color[] { Color.FromArgb(4, 8, 17) };
          g.FillPath(bg, disk);
        }
      }
      using (Pen rim = new Pen(Color.FromArgb(125, 190, 210, 235), 3))
        g.DrawEllipse(rim, 6, 6, 244, 244);
      using (GraphicsPath bird = new GraphicsPath()) {
        bird.AddBezier(27, 193, 45, 124, 70, 54, 139, 54);
        bird.AddBezier(139, 54, 175, 48, 201, 70, 187, 105);
        bird.AddLine(187, 105, 246, 137);
        bird.AddLine(246, 137, 181, 139);
        bird.AddBezier(181, 139, 163, 193, 104, 220, 43, 216);
        bird.AddBezier(43, 216, 71, 188, 87, 158, 91, 132);
        bird.AddBezier(91, 132, 67, 154, 46, 177, 27, 193);
        using (LinearGradientBrush plumage = new LinearGradientBrush(
          new Rectangle(25, 50, 220, 170), Color.FromArgb(2, 4, 9),
          Color.FromArgb(87, 105, 137), 35f))
          g.FillPath(plumage, bird);
      }
      using (Pen feather = new Pen(Color.FromArgb(120, 126, 148, 178), 4))
        g.DrawBezier(feather, 56, 184, 100, 135, 143, 127, 178, 147);
      using (SolidBrush eye = new SolidBrush(Color.FromArgb(240, 239, 246, 255)))
        g.FillEllipse(eye, 163, 87, 14, 14);
      using (SolidBrush pupil = new SolidBrush(Color.FromArgb(4, 8, 17)))
        g.FillEllipse(pupil, 169, 91, 6, 6);
      using (MemoryStream ms = new MemoryStream()) {
        b.Save(ms, ImageFormat.Png);
        byte[] png = ms.ToArray();
        using (FileStream fs = File.Create(path))
        using (BinaryWriter w = new BinaryWriter(fs)) {
          w.Write((ushort)0); w.Write((ushort)1); w.Write((ushort)1);
          w.Write((byte)0); w.Write((byte)0); w.Write((byte)0); w.Write((byte)0);
          w.Write((ushort)1); w.Write((ushort)32);
          w.Write((uint)png.Length); w.Write((uint)22); w.Write(png);
        }
      }
    }
  }
}
'@
Add-Type -TypeDefinition $ravenIconSource -ReferencedAssemblies "System.Drawing"
$iconPath = Join-Path $PWD "windows/runner/resources/app_icon.ico"
[MidnightRavenIcon]::Create($iconPath)
Write-Host "Generated custom raven Windows application icon."

Set-Content -Path $mainPath -Value $source -Encoding UTF8
Write-Host "Midnight Raven desktop wallpaper integration installed."
