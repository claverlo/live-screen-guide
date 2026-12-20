# Shared native helpers + the arrow overlay window. Dot-source this: . "$PSScriptRoot\common.ps1"
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @"
using System;
using System.IO;
using System.Text;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public static class Guide {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int k);
    [DllImport("user32.dll")] public static extern bool SetWindowDisplayAffinity(IntPtr h, uint a);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT p);
    [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr h, uint flags);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);

    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }

    public static bool LeftDown() { return (GetAsyncKeyState(1) & 0x8000) != 0; }

    public static IntPtr RootAt(int x, int y) {
        POINT p; p.X = x; p.Y = y;
        return GetAncestor(WindowFromPoint(p), 2);
    }
    public static string ProcName(IntPtr h) {
        if (h == IntPtr.Zero) return "";
        uint pid; GetWindowThreadProcessId(h, out pid);
        try { return System.Diagnostics.Process.GetProcessById((int)pid).ProcessName; } catch { return ""; }
    }
    public static string Title(IntPtr h) {
        var sb = new StringBuilder(512); GetWindowText(h, sb, 512); return sb.ToString();
    }
    // window rect relative to the virtual-screen origin; empty if unusable
    public static Rectangle WinRect(IntPtr h) {
        RECT r;
        if (h == IntPtr.Zero || !IsWindow(h) || IsIconic(h) || !GetWindowRect(h, out r)) return Rectangle.Empty;
        var vs = SystemInformation.VirtualScreen;
        return new Rectangle(r.Left - vs.Left, r.Top - vs.Top, r.Right - r.Left, r.Bottom - r.Top);
    }

    public static Bitmap Capture() {
        var vs = SystemInformation.VirtualScreen;
        var b = new Bitmap(vs.Width, vs.Height);
        using (var g = Graphics.FromImage(b)) g.CopyFromScreen(vs.Left, vs.Top, 0, 0, b.Size);
        return b;
    }

    // tiny grayscale fingerprint of one region, used to detect changes
    public static byte[] Thumb(Bitmap full, Rectangle r) {
        r = Rectangle.Intersect(r, new Rectangle(0, 0, full.Width, full.Height));
        if (r.Width < 40 || r.Height < 40) return null;
        const int W = 96, H = 60;
        var o = new byte[W * H];
        using (var t = new Bitmap(W, H)) {
            using (var g = Graphics.FromImage(t)) {
                g.InterpolationMode = InterpolationMode.Bilinear;
                g.DrawImage(full, new Rectangle(0, 0, W, H), r, GraphicsUnit.Pixel);
            }
            for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
                var c = t.GetPixel(x, y); o[y * W + x] = (byte)((c.R + c.G + c.B) / 3);
            }
        }
        return o;
    }
    public static double Diff(byte[] a, byte[] b) {
        if (a == null || b == null || a.Length != b.Length) return 1.0;
        int n = 0;
        for (int i = 0; i < a.Length; i++) if (Math.Abs(a[i] - b[i]) > 24) n++;
        return (double)n / a.Length;
    }

    // shrink, add grid + marker for the current arrow target, save atomically. Returns the scale used.
    public static double SaveShot(Bitmap full, string path, int maxW, bool grid, int mx, int my) {
        double scale = Math.Min(1.0, (double)maxW / full.Width);
        int w = (int)(full.Width * scale), h = (int)(full.Height * scale);
        using (var s = new Bitmap(w, h)) {
            using (var g = Graphics.FromImage(s)) {
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.DrawImage(full, 0, 0, w, h);
                using (var font = new Font("Consolas", 8, FontStyle.Bold))
                using (var bg = new SolidBrush(Color.FromArgb(190, 0, 0, 0))) {
                    if (grid) {
                        using (var pen = new Pen(Color.FromArgb(90, 255, 0, 255), 1)) {
                            for (int x = 100; x < w; x += 100) {
                                g.DrawLine(pen, x, 0, x, h);
                                g.FillRectangle(bg, x + 1, 0, 28, 13); g.DrawString(x.ToString(), font, Brushes.Yellow, x + 1, 0);
                                g.FillRectangle(bg, x + 1, h - 13, 28, 13); g.DrawString(x.ToString(), font, Brushes.Yellow, x + 1, h - 13);
                            }
                            for (int y = 100; y < h; y += 100) {
                                g.DrawLine(pen, 0, y, w, y);
                                g.FillRectangle(bg, 0, y + 1, 28, 13); g.DrawString(y.ToString(), font, Brushes.Yellow, 0, y + 1);
                                g.FillRectangle(bg, w - 28, y + 1, 28, 13); g.DrawString(y.ToString(), font, Brushes.Yellow, w - 28, y + 1);
                            }
                        }
                    }
                    if (mx >= 0) {
                        int x = (int)(mx * scale), y = (int)(my * scale);
                        using (var p = new Pen(Color.Cyan, 2)) {
                            g.DrawEllipse(p, x - 12, y - 12, 24, 24);
                            g.DrawLine(p, x - 18, y, x + 18, y); g.DrawLine(p, x, y - 18, x, y + 18);
                        }
                        g.FillRectangle(bg, x + 14, y - 26, 44, 13); g.DrawString("ARROW", font, Brushes.Cyan, x + 14, y - 26);
                    }
                }
            }
            string tmp = path + ".tmp.png";
            s.Save(tmp, ImageFormat.Png);
            File.Copy(tmp, path, true); File.Delete(tmp);
        }
        return scale;
    }
}

// Full-screen, transparent, click-through, never-focused, hidden-from-screenshots overlay that draws the arrow.
public class GuideOverlay : Form {
    public bool HasTarget;
    public int TX, TY, Phase;
    public string Label = "";
    static readonly Color Red = Color.FromArgb(235, 25, 25);

    public GuideOverlay() {
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        Bounds = SystemInformation.VirtualScreen;
        ShowInTaskbar = false;
        BackColor = Color.Magenta;
        TransparencyKey = Color.Magenta;
        DoubleBuffered = true;
    }
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams {
        get {
            CreateParams cp = base.CreateParams;
            cp.ExStyle |= 0x80000 | 0x20 | 0x80 | 0x08000000 | 0x8; // LAYERED|TRANSPARENT|TOOLWINDOW|NOACTIVATE|TOPMOST
            return cp;
        }
    }
    protected override void OnHandleCreated(EventArgs e) {
        base.OnHandleCreated(e);
        Guide.SetWindowDisplayAffinity(Handle, 0x11); // WDA_EXCLUDEFROMCAPTURE: our screenshots don't see the arrow
    }
    protected override void OnPaint(PaintEventArgs e) {
        if (!HasTarget) return;
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.None;
        g.TextRenderingHint = TextRenderingHint.SingleBitPerPixelGridFit;
        float dx = TX > Width / 2 ? -190 : 190, dy = TY > Height / 2 ? -170 : 170;
        float len = (float)Math.Sqrt(dx * dx + dy * dy), ux = dx / len, uy = dy / len;
        float tailX = TX + dx, tailY = TY + dy;
        float r = 30 + 8 * (float)Math.Sin(Phase / 4.0);
        using (var ring = new Pen(Red, 6)) g.DrawEllipse(ring, TX - r, TY - r, 2 * r, 2 * r);
        using (var pen = new Pen(Red, 10)) {
            pen.CustomEndCap = new AdjustableArrowCap(4, 4);
            g.DrawLine(pen, tailX, tailY, TX + ux * 42, TY + uy * 42);
        }
        if (!string.IsNullOrEmpty(Label)) {
            using (var f = new Font("Segoe UI", 18, FontStyle.Bold))
            using (var br = new SolidBrush(Red)) {
                var s = g.MeasureString(Label, f);
                float bw = s.Width + 20, bh = s.Height + 10;
                float bx = tailX - bw / 2, by = uy > 0 ? tailY + 6 : tailY - bh - 6;
                bx = Math.Max(4, Math.Min(bx, Width - bw - 4));
                by = Math.Max(4, Math.Min(by, Height - bh - 4));
                g.FillRectangle(br, bx, by, bw, bh);
                g.DrawString(Label, f, Brushes.White, bx + 10, by + 5);
            }
        }
    }
}
"@
[Guide]::SetProcessDPIAware() | Out-Null

function Save-GuideInfo([string]$Dir, [double]$Scale) {
    $vs = [System.Windows.Forms.SystemInformation]::VirtualScreen
    @{ left = $vs.Left; top = $vs.Top; scale = $Scale } | ConvertTo-Json -Compress |
        Set-Content "$Dir\screen.json" -Encoding ascii
}
