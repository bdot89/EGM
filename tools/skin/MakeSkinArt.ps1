# EGM :: skin art (15 Dec 2026), cut 1:1 from the user's window pictures in this folder (browse-source.webp, 1024 x 1024;
# window x 52..976, y 186..836). Every painted word is taken out: the addon writes its own text. Writes ..\..\media\*.tga.
#   logo        128 x 128   the round EGM emblem (black around it made clear)
#   title      1024 x 64    the title strip right of the emblem, without its two titles
#   close        64 x 64    the red X button
#   btn-gold, btn-dark, btn-red, btn-brown, btn-small, btn-green   128 x 32, three parts: caps 0-15 and 112-127
#   tab-on, tab-off          128 x 32, three parts
#   input                    128 x 32, three parts (the search icon and hint taken out)
#   panel-head, sel, colhead 128 x 32, three parts
#   panel, list, window      64 x 64, nine parts: corners 16 px
#   dot                      16 x 16   the green sync light
# Run: powershell -ExecutionPolicy Bypass -File MakeSkinArt.ps1 [-Sheet out.png]
param([string]$Sheet = '')
$ErrorActionPreference = 'Stop'
$src = Join-Path $PSScriptRoot 'browse-source.webp'
$out = Join-Path $PSScriptRoot '..\..\media'
if (-not (Test-Path $out)) { New-Item -ItemType Directory $out | Out-Null }
$out = (Resolve-Path $out).Path
Add-Type -AssemblyName PresentationCore, WindowsBase, System.Drawing
Add-Type -ReferencedAssemblies System.Drawing, PresentationCore, WindowsBase, System.Xaml -TypeDefinition @"
using System; using System.IO; using System.Drawing; using System.Drawing.Imaging; using System.Collections.Generic;
public static class EgmArt {
  static int N, M; static double[] v;                        // r, g, b, a per pixel
  public static List<string> Made = new List<string>();
  public static void Load(string path) {
    using (var fs = File.OpenRead(path)) {
      var dec = System.Windows.Media.Imaging.BitmapDecoder.Create(fs, System.Windows.Media.Imaging.BitmapCreateOptions.PreservePixelFormat, System.Windows.Media.Imaging.BitmapCacheOption.OnLoad);
      var c = new System.Windows.Media.Imaging.FormatConvertedBitmap(dec.Frames[0], System.Windows.Media.PixelFormats.Bgra32, null, 0);
      N = c.PixelWidth; M = c.PixelHeight; var px = new byte[N * M * 4]; c.CopyPixels(px, N * 4, 0);
      v = new double[N * M * 4];
      for (int i = 0; i < N * M; i++) { v[i * 4] = px[i * 4 + 2]; v[i * 4 + 1] = px[i * 4 + 1]; v[i * 4 + 2] = px[i * 4]; v[i * 4 + 3] = 255; }
    }
  }
  // fills a box smoothly from the pixels round it (takes painted words out)
  public static void Clear(int x1, int y1, int x2, int y2) {
    int w = x2 - x1 + 1, h = y2 - y1 + 1;
    for (int c = 0; c < 3; c++) {
      var t = new double[w + 2, h + 2];
      for (int y = 0; y < h + 2; y++) for (int x = 0; x < w + 2; x++) t[x, y] = v[((y1 - 1 + y) * N + x1 - 1 + x) * 4 + c];
      for (int y = 1; y <= h; y++) for (int x = 1; x <= w; x++) t[x, y] = t[x, 0] + (t[x, h + 1] - t[x, 0]) * y / (h + 1);
      int it = Math.Min(1500, 40 * Math.Max(w, h));
      for (int n = 0; n < it; n++) for (int y = 1; y <= h; y++) for (int x = 1; x <= w; x++) t[x, y] += 1.7 * ((t[x - 1, y] + t[x + 1, y] + t[x, y - 1] + t[x, y + 1]) / 4 - t[x, y]);
      for (int y = 1; y <= h; y++) for (int x = 1; x <= w; x++) v[((y1 - 1 + y) * N + x1 - 1 + x) * 4 + c] = Math.Max(0, Math.Min(255, t[x, y]));
    }
  }
  // fills a box row by row from its left and right neighbours (for long thin strips: keeps the vertical gradient)
  public static void ClearRows(int x1, int y1, int x2, int y2) {
    for (int y = y1; y <= y2; y++) for (int c = 0; c < 3; c++) {
      double a = v[(y * N + x1 - 1) * 4 + c], b = v[(y * N + x2 + 1) * 4 + c];
      for (int x = x1; x <= x2; x++) v[(y * N + x) * 4 + c] = a + (b - a) * (x - x1 + 1) / (x2 - x1 + 2);
    }
  }
  static double At(double x, double y, int c) {
    x -= 0.5; y -= 0.5; int xi = (int)Math.Floor(x), yi = (int)Math.Floor(y); double fx = x - xi, fy = y - yi, o = 0;
    for (int j = 0; j < 2; j++) for (int i = 0; i < 2; i++) {
      int q = (Math.Max(0, Math.Min(M - 1, yi + j)) * N + Math.Max(0, Math.Min(N - 1, xi + i))) * 4;
      o += v[q + c] * (i == 0 ? 1 - fx : fx) * (j == 0 ? 1 - fy : fy);
    }
    return o;
  }
  static double[] Px(double x, double y) { return new[] { At(x, y, 0), At(x, y, 1), At(x, y, 2), 255.0 }; }
  static byte B(double x) { return (byte)Math.Max(0, Math.Min(255, x + 0.5)); }
  static void Save(string file, int w, int h, Func<double, double, double[]> f) {
    var o = new byte[18 + w * h * 4]; o[2] = 2; o[12] = (byte)(w & 255); o[13] = (byte)(w >> 8); o[14] = (byte)(h & 255); o[15] = (byte)(h >> 8); o[16] = 32; o[17] = 8;
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
      double[] s = new double[4];
      for (int j = 0; j < 2; j++) for (int i = 0; i < 2; i++) { var c = f(x + 0.25 + 0.5 * i, y + 0.25 + 0.5 * j); for (int k = 0; k < 4; k++) s[k] += c[k] / 4; }
      int p = 18 + ((h - 1 - y) * w + x) * 4; o[p] = B(s[2]); o[p + 1] = B(s[1]); o[p + 2] = B(s[0]); o[p + 3] = B(s[3]);
    }
    File.WriteAllBytes(file, o); Made.Add(file);
  }
  public static void Crop(string file, double x1, double y1, double x2, double y2, int w, int h) {
    Save(file, w, h, (u, t) => Px(x1 + (x2 - x1) * u / w, y1 + (y2 - y1) * t / h));
  }
  // black round the picture becomes clear
  public static void CropKey(string file, double x1, double y1, double x2, double y2, int w, int h, double lo, double hi) {
    Save(file, w, h, (u, t) => { var c = Px(x1 + (x2 - x1) * u / w, y1 + (y2 - y1) * t / h); double m = Math.Max(c[0], Math.Max(c[1], c[2]));
      double a = Math.Max(0, Math.Min(1, (m - lo) / (hi - lo))); if (a > 0 && a < 1) { for (int k = 0; k < 3; k++) c[k] = c[k] / a; } c[3] = 255 * a; return c; });
  }
  // three parts: the caps as wide as half the height, the middle a stretch of the inside
  public static void Three(string file, int x1, int y1, int x2, int y2) {
    double h = y2 - y1, w = x2 - x1, cap = h / 2;
    Save(file, 128, 32, (u, t) => {
      double y = y1 + t / 32 * h, x;
      if (u < 16) x = x1 + u / 16 * cap; else if (u >= 112) x = x2 - (128 - u) / 16 * cap; else x = x1 + cap + (u - 16) / 96 * (w - 2 * cap);
      return Px(x, y); });
  }
  // nine parts: real corners (16 px), edges and middle stretched; middle keeps the vertical run of the source
  public static void Nine(string file, int x1, int y1, int x2, int y2) {
    double w = x2 - x1, h = y2 - y1, k = 16;
    Save(file, 64, 64, (u, t) => {
      double x = u < 16 ? x1 + u / 16 * k : u >= 48 ? x2 - (64 - u) / 16 * k : x1 + k + (u - 16) / 32 * (w - 2 * k);
      double y = t < 16 ? y1 + t / 16 * k : t >= 48 ? y2 - (64 - t) / 16 * k : y1 + k + (t - 16) / 32 * (h - 2 * k);
      return Px(x, y); });
  }
  // nine parts with a flat middle (a list: its rows are not part of the frame)
  public static void NineFlat(string file, int x1, int y1, int x2, int y2, int sx, int sy) {
    double w = x2 - x1, h = y2 - y1, k = 16; var mid = Px(sx, sy);
    Save(file, 64, 64, (u, t) => {
      bool cx = u >= 16 && u < 48, cy = t >= 16 && t < 48;
      double x = u < 16 ? x1 + u / 16 * k : u >= 48 ? x2 - (64 - u) / 16 * k : x1 + w / 2;
      double y = t < 16 ? y1 + t / 16 * k : t >= 48 ? y2 - (64 - t) / 16 * k : y1 + h / 2;
      if (cx && cy) return mid;
      var c = Px(x, y);
      // the inner part of an edge or corner takes the middle colour once past the border (rows painted there stay out)
      double dx = u < 16 ? u : u >= 48 ? 64 - u : 99, dy = t < 16 ? t : t >= 48 ? 64 - t : 99;
      if (Math.Min(dx, dy) > 7 && !(dx < 12 && dy < 12)) return mid;
      return c; });
  }
  // nine parts from the window's bottom-right corner (the other corners hold the emblem, the X and the tabs), mirrored;
  // edges from the middle of the right and bottom edge, a flat middle
  // k = source pixels a corner covers, bw = source border width (inside it the middle colour from mx, my)
  public static void NineMirror(string file, int rx, int by, int ex, int ey, int mx, int my, double k, double bw) {
    var mid = Px(mx, my);
    Save(file, 64, 64, (u, t) => {
      double du = (u < 32 ? u : 64 - u) / 16 * k, dt = (t < 32 ? t : 64 - t) / 16 * k;   // source px from the outer edge
      bool eu = du < k, et = dt < k;
      if (!eu && !et) return mid;
      if (eu && et) { if (du > bw && dt > bw) return mid; return Px(rx - du, by - dt); }
      if (eu) return du > bw ? mid : Px(rx - du, ey);
      return dt > bw ? mid : Px(ex, by - dt); });
  }
  // the emblem: a disc, and the gold points of its compass ring (warm colours) a little further out
  public static void Logo(string file, double cx, double cy, double r1, double r2, double half) {
    Save(file, 128, 128, (u, t) => {
      double x = cx - half + u / 128 * 2 * half, y = cy - half + t / 128 * 2 * half; var c = Px(x, y);
      double d = Math.Sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
      double warm = Math.Max(0, Math.Min(1, (c[0] - c[2] - 18) / 20.0)) * Math.Max(0, Math.Min(1, (Math.Max(c[0], c[1]) - 60) / 30.0));
      double a = d <= r1 ? 1 : d <= r1 + 1.5 ? Math.Max(warm, (r1 + 1.5 - d) / 1.5) : d <= r2 ? warm : 0;
      c[3] = 255 * a; return c; });
  }
  public static void Sheet(string outp) {
    int cols = 4, cell = 260; var b = new Bitmap(cols * cell, ((Made.Count + cols - 1) / cols) * cell, PixelFormat.Format32bppArgb);
    using (var g = Graphics.FromImage(b)) {
      g.Clear(Color.FromArgb(255, 60, 90, 60));
      for (int i = 0; i < Made.Count; i++) {
        var d = File.ReadAllBytes(Made[i]); int w = d[12] + d[13] * 256, h = d[14] + d[15] * 256;
        var bm = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) { int p = 18 + ((h - 1 - y) * w + x) * 4; bm.SetPixel(x, y, Color.FromArgb(d[p + 3], d[p + 2], d[p + 1], d[p])); }
        double s = Math.Min(240.0 / w, 220.0 / h); int cx = (i % cols) * cell, cy = (i / cols) * cell;
        g.DrawImage(bm, cx + 10, cy + 10, (int)(w * s), (int)(h * s));
        g.DrawString(Path.GetFileNameWithoutExtension(Made[i]), new Font("Arial", 11), Brushes.White, cx + 10, cy + 236);
      }
    }
    b.Save(outp);
  }
}
"@
[EgmArt]::Load($src)
function T([string]$n) { Join-Path $out ($n + '.tga') }
# words out first (the cuts below read the cleaned picture)
[EgmArt]::ClearRows(119, 196, 336, 222)      # "EGM - Error Guild Market v1.2.0"
[EgmArt]::ClearRows(440, 196, 588, 222)      # "Error Guild Market"
[EgmArt]::Clear(714, 810, 772, 825)          # Buy
[EgmArt]::Clear(800, 810, 864, 825)          # Deliver
[EgmArt]::Clear(890, 810, 954, 825)          # Close
[EgmArt]::Clear(882, 264, 947, 279)          # Reset
[EgmArt]::Clear(641, 739, 676, 753)          # Stack
[EgmArt]::Clear(810, 643, 857, 656)          # Buy 1
[EgmArt]::Clear(74, 841, 120, 862)           # Browse (tab)
[EgmArt]::Clear(137, 840, 178, 857)          # Buy (tab)
[EgmArt]::Clear(126, 263, 324, 279)          # search icon and hint
[EgmArt]::ClearRows(70, 304, 226, 322)       # Show
[EgmArt]::ClearRows(66, 334, 228, 352)       # All
[EgmArt]::ClearRows(247, 305, 966, 322)      # column titles and their dividers

[EgmArt]::Logo((T 'logo'), 76.5, 215.5, 29, 41, 42)
[EgmArt]::Crop((T 'title'), 114, 190, 934, 228, 1024, 64)
[EgmArt]::Crop((T 'close'), 934, 190, 974, 228, 64, 64)
[EgmArt]::Three((T 'btn-gold'), 703, 805, 783, 830)
[EgmArt]::Three((T 'btn-dark'), 791, 805, 873, 830)
[EgmArt]::Three((T 'btn-red'), 881, 805, 963, 830)
[EgmArt]::Three((T 'btn-brown'), 873, 259, 956, 284)
[EgmArt]::Three((T 'btn-small'), 636, 734, 681, 758)
[EgmArt]::Three((T 'btn-green'), 803, 639, 863, 660)
[EgmArt]::Three((T 'tab-on'), 64, 834, 128, 869)
[EgmArt]::Three((T 'tab-off'), 129, 834, 186, 863)
[EgmArt]::Three((T 'input'), 120, 258, 330, 284)
[EgmArt]::Three((T 'panel-head'), 59, 300, 236, 328)
[EgmArt]::Three((T 'sel'), 60, 330, 235, 357)
[EgmArt]::Three((T 'colhead'), 241, 300, 973, 328)
[EgmArt]::NineMirror((T 'panel'), 236, 801, 150, 600, 150, 775, 12, 4)
[EgmArt]::NineMirror((T 'list'), 973, 669, 600, 500, 950, 605, 12, 4)
[EgmArt]::NineMirror((T 'window'), 978, 838, 600, 500, 600, 245, 12, 5)
[EgmArt]::Crop((T 'dot'), 62, 810, 78, 826, 16, 16)
if ($Sheet -ne '') { [EgmArt]::Sheet($Sheet) }
'made ' + [EgmArt]::Made.Count + ' textures in ' + $out
