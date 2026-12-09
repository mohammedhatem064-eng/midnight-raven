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


# Generate a custom raven .ico using only PowerShell/.NET primitives.
# This avoids System.Drawing.Common dependencies on hosted Windows runners.
$iconPath = Join-Path $PWD "windows/runner/resources/app_icon.ico"
$iconDir = Split-Path $iconPath
New-Item -ItemType Directory -Force -Path $iconDir | Out-Null
$w = 64; $h = 64
$rgba = New-Object byte[] ($w * $h * 4)
function Set-Pixel([int]$x,[int]$y,[byte]$r,[byte]$g,[byte]$b,[byte]$a=255) {
  if ($x -lt 0 -or $y -lt 0 -or $x -ge $w -or $y -ge $h) { return }
  $i = (($y * $w) + $x) * 4
  $rgba[$i] = $b; $rgba[$i+1] = $g; $rgba[$i+2] = $r; $rgba[$i+3] = $a
}
function In-Polygon([double]$x,[double]$y,[double[][]]$pts) {
  $inside = $false; $j = $pts.Count - 1
  for ($i=0; $i -lt $pts.Count; $i++) {
    $xi=$pts[$i][0]; $yi=$pts[$i][1]; $xj=$pts[$j][0]; $yj=$pts[$j][1]
    if ((($yi -gt $y) -ne ($yj -gt $y)) -and
        ($x -lt (($xj-$xi)*($y-$yi)/(($yj-$yi)+0.000001)+$xi))) { $inside = -not $inside }
    $j=$i
  }
  return $inside
}
$bird = @(
  [double[]]@(7,49), [double[]]@(12,35), [double[]]@(17,20),
  [double[]]@(29,11), [double[]]@(42,12), [double[]]@(49,20),
  [double[]]@(46,29), [double[]]@(61,36), [double[]]@(45,37),
  [double[]]@(40,49), [double[]]@(26,56), [double[]]@(12,55)
)
for($y=0;$y -lt $h;$y++){ for($x=0;$x -lt $w;$x++){
  $dx=$x-31.5; $dy=$y-31.5; $d=[Math]::Sqrt($dx*$dx+$dy*$dy)
  if($d -le 30){
    $shade=[Math]::Max(4,[Math]::Min(45,[int](42-($d/30*34))))
    Set-Pixel $x $y 18 28 $shade
  }
  if(In-Polygon $x $y $bird){ Set-Pixel $x $y 102 119 151 }
  # Feather sweep gives the silhouette a recognizable raven wing.
  $wingY=48 - [Math]::Abs(($x-29)*0.55)
  if($x -ge 12 -and $x -le 45 -and [Math]::Abs($y-$wingY) -lt 1.4){
    Set-Pixel $x $y 178 193 216
  }
  $ex=$x-42; $ey=$y-21
  if(($ex*$ex+$ey*$ey) -le 5){ Set-Pixel $x $y 244 248 255 }
  if(($ex*$ex+$ey*$ey) -le 1){ Set-Pixel $x $y 8 12 20 }
}}
$maskStride = [int]([Math]::Ceiling($w / 32) * 4)
$mask = New-Object byte[] ($maskStride * $h)
$pixelBytes = $rgba.Length
$dibSize = 40
$andMaskBytes = $mask.Length
$imgSize = $dibSize + $pixelBytes + $andMaskBytes
$ms = New-Object System.IO.MemoryStream
$bw = New-Object System.IO.BinaryWriter($ms)
$bw.Write([UInt16]0); $bw.Write([UInt16]1); $bw.Write([UInt16]1)
$bw.Write([byte]$w); $bw.Write([byte]$h); $bw.Write([byte]0); $bw.Write([byte]0)
$bw.Write([UInt16]1); $bw.Write([UInt16]32); $bw.Write([UInt32]$imgSize); $bw.Write([UInt32]22)
$bw.Write([UInt32]$dibSize); $bw.Write([Int32]$w); $bw.Write([Int32]($h*2))
$bw.Write([UInt16]1); $bw.Write([UInt16]32); $bw.Write([UInt32]0)
$bw.Write([UInt32]$pixelBytes); $bw.Write([Int32]0); $bw.Write([Int32]0)
$bw.Write([UInt32]0); $bw.Write([UInt32]0)
for($row=$h-1;$row -ge 0;$row--){
  $offset=$row*$w*4
  $bw.Write($rgba,$offset,$w*4)
}
$bw.Write($mask); $bw.Flush()
[System.IO.File]::WriteAllBytes($iconPath,$ms.ToArray())
$bw.Dispose(); $ms.Dispose()
Write-Host "Generated custom raven Windows application icon."

Set-Content -Path $mainPath -Value $source -Encoding UTF8
Write-Host "Midnight Raven desktop wallpaper integration installed."
