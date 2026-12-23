# Art diary server: serves art-diary.html at http://localhost:8765/art-diary.html
# and tells the diary which song is playing on this computer (Spotify, YouTube in a browser, any app
# that shows in the Windows media controls). Only this computer can reach it. Close the window to stop it.
param([int]$Port = 8765, [switch]$Open)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$page = Join-Path $here 'art-diary.html'

Add-Type -AssemblyName System.Runtime.WindowsRuntime
$asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Wait-WinRt($op, [Type]$type) {
    $t = $asTaskGeneric.MakeGenericMethod($type).Invoke($null, @($op))
    $null = $t.Wait(3000)
    if ($t.IsCompleted) { $t.Result } else { $null }
}
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$MgrType = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]
$PropType = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties]
$script:mgr = $null

function Get-NowPlaying {
    try {
        if (-not $script:mgr) { $script:mgr = Wait-WinRt ($MgrType::RequestAsync()) $MgrType }
        $sessions = @($script:mgr.GetSessions())
        if ($sessions.Count -eq 0) { return '{"title":"","playing":false}' }
        $pick = $sessions | Where-Object { $_.GetPlaybackInfo().PlaybackStatus.ToString() -eq 'Playing' } | Select-Object -First 1
        if (-not $pick) { $pick = $script:mgr.GetCurrentSession() }
        if (-not $pick) { $pick = $sessions[0] }
        $script:sess = $pick
        $p = Wait-WinRt ($pick.TryGetMediaPropertiesAsync()) $PropType
        $status = $pick.GetPlaybackInfo().PlaybackStatus.ToString()
        $tl = $pick.GetTimelineProperties()
        $pos = $tl.Position.TotalSeconds
        $end = $tl.EndTime.TotalSeconds
        if ($status -eq 'Playing' -and $tl.LastUpdatedTime.Year -gt 2000) { $pos += ([DateTimeOffset]::Now - $tl.LastUpdatedTime).TotalSeconds }
        if ($end -gt 0) { $pos = [Math]::Max(0, [Math]::Min($pos, $end)) }
        [pscustomobject]@{
            title   = if ($p) { $p.Title } else { '' }
            artist  = if ($p) { $p.Artist } else { '' }
            album   = if ($p) { $p.AlbumTitle } else { '' }
            app     = $pick.SourceAppUserModelId
            status  = $status
            playing = ($status -eq 'Playing')
            pos     = [Math]::Round($pos, 1)
            dur     = [Math]::Round($end, 1)
        } | ConvertTo-Json -Compress
    } catch {
        $script:mgr = $null
        '{"title":"","playing":false,"error":true}'
    }
}

# play/pause, next and previous for the song the diary is showing
$script:sess = $null
function Invoke-Control([string]$a) {
    try {
        if (-not $script:mgr) { $script:mgr = Wait-WinRt ($MgrType::RequestAsync()) $MgrType }
        $s = $script:sess
        if (-not $s) { $s = $script:mgr.GetCurrentSession() }
        if (-not $s) { return '{"ok":false}' }
        $op = switch ($a) {
            'prev'   { $s.TrySkipPreviousAsync() }
            'next'   { $s.TrySkipNextAsync() }
            'toggle' { $s.TryTogglePlayPauseAsync() }
            'pause'  { $s.TryPauseAsync() }
            'stop'   {
                # apps that can't stop (Spotify, browsers) are paused instead
                if ($s.GetPlaybackInfo().Controls.IsStopEnabled) { $s.TryStopAsync() } else { $s.TryPauseAsync() }
            }
            'play'   { $s.TryPlayAsync() }
            default  { $null }
        }
        if (-not $op) { return '{"ok":false}' }
        $r = Wait-WinRt $op ([bool])
        if ($r) { '{"ok":true}' } else { '{"ok":false}' }
    } catch {
        $script:mgr = $null
        '{"ok":false}'
    }
}

# how loud the bass, middle and high sounds are right now, so the cassette can move with the song.
# Only these numbers are measured. No sound is recorded, saved or sent anywhere.
$script:hasLevels = $false
try {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

// Measures how loud the bass, middle and high sounds are in whatever this computer is playing.
// Only three small numbers per moment are kept (about one second of them). No sound is saved or sent anywhere.
namespace ArtDiary {
  [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class DevEnum { }
  [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IDevEnum { [PreserveSig] int EnumAudioEndpoints(int f, int m, out IntPtr c); [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IDev d); }
  [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IDev { [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); [PreserveSig] int OpenPropertyStore(int a, out IntPtr p); [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id); }
  [ComImport, Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IClient {
    [PreserveSig] int Initialize(int mode, int flags, long dur, long per, IntPtr fmt, IntPtr session);
    [PreserveSig] int GetBufferSize(out uint n); [PreserveSig] int GetStreamLatency(out long l); [PreserveSig] int GetCurrentPadding(out uint n);
    [PreserveSig] int IsFormatSupported(int m, IntPtr f, out IntPtr c); [PreserveSig] int GetMixFormat(out IntPtr f); [PreserveSig] int GetDevicePeriod(out long a, out long b);
    [PreserveSig] int Start(); [PreserveSig] int Stop(); [PreserveSig] int Reset(); [PreserveSig] int SetEventHandle(IntPtr h);
    [PreserveSig] int GetService(ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
  [ComImport, Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface ICapture { [PreserveSig] int GetBuffer(out IntPtr d, out uint n, out uint flags, out ulong a, out ulong b); [PreserveSig] int ReleaseBuffer(uint n); [PreserveSig] int GetNextPacketSize(out uint n); }

  public static class Levels {
    const int N = 64;
    static readonly byte[] ring = new byte[N * 3];
    static long seq = 0; static int lastAsk; static Thread th; static readonly object L = new object();
    public static string Error = "";
    public static string Get(long since) {
      lastAsk = Environment.TickCount;
      lock (L) {
        if (th == null || !th.IsAlive) { th = new Thread(Run); th.IsBackground = true; th.SetApartmentState(ApartmentState.MTA); th.Start(); }
        if (since < 0 || since > seq) since = seq;
        long from = Math.Max(since, seq - 50); var sb = new StringBuilder();
        for (long i = from; i < seq; i++) for (int k = 0; k < 3; k++) sb.Append(ring[(int)(i % N) * 3 + k].ToString("x2"));
        return "{\"n\":" + seq + ",\"v\":\"" + sb + "\",\"ok\":" + (Error == "" ? "true" : "false") + "}";
      }
    }
    static bool Wanted() { return unchecked(Environment.TickCount - lastAsk) < 4000; }
    static void Run() { while (Wanted()) { try { Capture(); Error = ""; } catch (Exception e) { Error = e.Message; Thread.Sleep(1000); } } }
    static void Ck(int hr) { if (hr < 0) Marshal.ThrowExceptionForHR(hr); }
    static string DefId(IDevEnum en) { IDev d; if (en.GetDefaultAudioEndpoint(0, 1, out d) < 0) return ""; string s; d.GetId(out s); Marshal.ReleaseComObject(d); return s; }
    static byte B(double e, int n) { double v = Math.Sqrt(e / Math.Max(1, n)); return (byte)Math.Min(255, Math.Round(Math.Sqrt(v) * 255)); }
    static void Capture() {
      var en = (IDevEnum)(new DevEnum()); IDev dev; Ck(en.GetDefaultAudioEndpoint(0, 1, out dev)); string id; dev.GetId(out id);
      object o; var g = typeof(IClient).GUID; Ck(dev.Activate(ref g, 23, IntPtr.Zero, out o)); var c = (IClient)o; IntPtr f; Ck(c.GetMixFormat(out f));
      try {
        int tag = (ushort)Marshal.ReadInt16(f, 0), ch = Marshal.ReadInt16(f, 2), rate = Marshal.ReadInt32(f, 4), align = Marshal.ReadInt16(f, 12), bits = Marshal.ReadInt16(f, 14);
        bool flt = tag == 3 || (tag == 0xFFFE && Marshal.ReadInt32(f, 24) == 3);
        if (!(flt && bits == 32) && bits != 16) throw new Exception("sound format not supported");
        Ck(c.Initialize(0, 0x20000, 2000000, 0, f, IntPtr.Zero));
        g = typeof(ICapture).GUID; Ck(c.GetService(ref g, out o)); var cap = (ICapture)o; Ck(c.Start());
        double al = 1 - Math.Exp(-2 * Math.PI * 140 / rate), ah = 1 - Math.Exp(-2 * Math.PI * 2500 / rate), l1 = 0, l2 = 0, h1 = 0, eb = 0, em = 0, eh = 0; int cnt = 0, blk = rate / 50, chk = Environment.TickCount;
        byte[] buf = new byte[0];
        while (Wanted()) {
          uint n; Ck(cap.GetNextPacketSize(out n));
          if (n == 0) { Thread.Sleep(8); if (unchecked(Environment.TickCount - chk) > 3000) { chk = Environment.TickCount; if (DefId(en) != id) break; } continue; }
          IntPtr p; uint fl; ulong a, b; Ck(cap.GetBuffer(out p, out n, out fl, out a, out b)); int len = (int)n * align;
          if (buf.Length < len) buf = new byte[len]; bool sil = (fl & 2) != 0; if (!sil) Marshal.Copy(p, buf, 0, len); Ck(cap.ReleaseBuffer(n));
          for (int i = 0; i < n; i++) {
            double x = 0; if (!sil) { int q = i * align, m = Math.Min(ch, 2); for (int k = 0; k < m; k++) x += flt ? BitConverter.ToSingle(buf, q + k * 4) : BitConverter.ToInt16(buf, q + k * 2) / 32768.0; x /= m; }
            l1 += al * (x - l1); l2 += al * (l1 - l2); h1 += ah * (x - h1); double hi = x - h1, mid = h1 - l2; eb += l2 * l2; em += mid * mid; eh += hi * hi;
            if (++cnt >= blk) { lock (L) { int r = (int)(seq % N) * 3; ring[r] = B(eb, cnt); ring[r + 1] = B(em, cnt); ring[r + 2] = B(eh, cnt); seq++; } eb = em = eh = 0; cnt = 0; }
          }
        }
        c.Stop();
      } finally { Marshal.FreeCoTaskMem(f); Marshal.ReleaseComObject(c); Marshal.ReleaseComObject(dev); Marshal.ReleaseComObject(en); }
    }
  }
}
'@
    $script:hasLevels = $true
} catch { Write-Host 'The cassette will use a simple beat (sound levels are not available).' }

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
try { $listener.Start() } catch {
    # already running in another window: just open the diary
    $up = $false
    try { $up = (Invoke-WebRequest "http://localhost:$Port/art-diary.html" -UseBasicParsing -Method Head -TimeoutSec 5).StatusCode -eq 200 } catch {}
    if ($up) {
        Write-Host 'The art diary is already running. Opening it now.'
        if ($Open) { Start-Process "http://localhost:$Port/art-diary.html" }
        exit 0
    }
    Write-Host "The diary could not start, because another program is using port $Port. Close that program and try again."
    exit 1
}
Write-Host "Art diary is running at http://localhost:$Port/art-diary.html"
Write-Host "Keep this window open while you use the diary. Close it to stop."
if ($Open) { Start-Process "http://localhost:$Port/art-diary.html" }
$utf8 = New-Object System.Text.UTF8Encoding($false)
while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    $res = $ctx.Response
    try {
        $path = $ctx.Request.Url.AbsolutePath
        if ($path -eq '/' -or $path -eq '/art-diary.html') {
            $bytes = [IO.File]::ReadAllBytes($page)
            $res.ContentType = 'text/html; charset=utf-8'
            $res.Headers.Add('Cache-Control', 'no-cache')
        } elseif ($path -eq '/nowplaying') {
            $bytes = $utf8.GetBytes((Get-NowPlaying))
            $res.ContentType = 'application/json; charset=utf-8'
            $res.Headers.Add('Cache-Control', 'no-store')
        } elseif ($path -eq '/levels' -and $script:hasLevels) {
            $since = [long]-1
            $null = [long]::TryParse($ctx.Request.QueryString['since'], [ref]$since)
            $bytes = $utf8.GetBytes([ArtDiary.Levels]::Get($since))
            $res.ContentType = 'application/json; charset=utf-8'
            $res.Headers.Add('Cache-Control', 'no-store')
        } elseif ($path -eq '/control' -and $ctx.Request.HttpMethod -eq 'POST') {
            # only the diary itself may press the buttons
            $origin = $ctx.Request.Headers['Origin']
            if ($origin -and $origin -ne "http://localhost:$Port") {
                $res.StatusCode = 403
                $bytes = $utf8.GetBytes('{"ok":false}')
            } else {
                $bytes = $utf8.GetBytes((Invoke-Control $ctx.Request.QueryString['a']))
            }
            $res.ContentType = 'application/json; charset=utf-8'
            $res.Headers.Add('Cache-Control', 'no-store')
        } else {
            $res.StatusCode = 404
            $bytes = $utf8.GetBytes('Not found')
        }
        $res.ContentLength64 = $bytes.Length
        if ($ctx.Request.HttpMethod -ne 'HEAD') { $res.OutputStream.Write($bytes, 0, $bytes.Length) }
    } catch {
        try { $res.StatusCode = 500 } catch {}
    } finally {
        $res.Close()
    }
}
