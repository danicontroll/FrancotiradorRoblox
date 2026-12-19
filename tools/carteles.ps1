# Convierte assets/carteles/cartel_N.png en texto (480x640, 16 colores) para
# verlos en Studio sin subirlos a Roblox. Lo usa generar_place.ps1.
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Text;
public static class Carteles {
  public static string Convert(string path, int w, int h) {
    var px = new double[w * h, 3];
    using (var src = new Bitmap(path))
    using (var bmp = new Bitmap(w, h)) {
      using (var g = Graphics.FromImage(bmp)) {
        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
        g.PixelOffsetMode = PixelOffsetMode.HighQuality;
        g.DrawImage(src, 0, 0, w, h);
      }
      for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
        var c = bmp.GetPixel(x, y); int i = y * w + x;
        px[i, 0] = c.R; px[i, 1] = c.G; px[i, 2] = c.B;
      }
    }
    // Paleta: k-medias. Los centros iniciales son los colores mas separados.
    const int K = 16; int n = w * h, step = 23;
    var pal = new double[K, 3];
    for (int d = 0; d < 3; d++) pal[0, d] = px[0, d];
    for (int k = 1; k < K; k++) {
      double far = -1; int best = 0;
      for (int i = 0; i < n; i += step) {
        double near = double.MaxValue;
        for (int j = 0; j < k; j++) near = Math.Min(near, Dist(px, i, pal, j));
        if (near > far) { far = near; best = i; }
      }
      for (int d = 0; d < 3; d++) pal[k, d] = px[best, d];
    }
    for (int round = 0; round < 20; round++) {
      var sum = new double[K, 4];
      for (int i = 0; i < n; i += 5) {
        int k = Near(px, i, pal, K);
        for (int d = 0; d < 3; d++) sum[k, d] += px[i, d];
        sum[k, 3]++;
      }
      for (int k = 0; k < K; k++) if (sum[k, 3] > 0)
        for (int d = 0; d < 3; d++) pal[k, d] = sum[k, d] / sum[k, 3];
    }
    var data = new byte[(n / 2 + 2) / 3 * 3];
    for (int i = 0; i < n; i++) {
      int k = Near(px, i, pal, K);
      data[i / 2] |= (byte)(i % 2 == 0 ? k << 4 : k);
    }
    var text = new StringBuilder(w + ";" + h + ";");
    for (int k = 0; k < K; k++) for (int d = 0; d < 3; d++)
      text.Append(((int)Math.Round(pal[k, d])).ToString("x2"));
    return text.Append(";").Append(System.Convert.ToBase64String(data)).ToString();
  }
  static double Dist(double[,] a, int i, double[,] b, int k) {
    double r = a[i, 0] - b[k, 0], g = a[i, 1] - b[k, 1], c = a[i, 2] - b[k, 2];
    return r * r + g * g + c * c;
  }
  static int Near(double[,] a, int i, double[,] b, int count) {
    int best = 0; double min = double.MaxValue;
    for (int k = 0; k < count; k++) { double d = Dist(a, i, b, k); if (d < min) { min = d; best = k; } }
    return best;
  }
}
'@

function Get-CartelXml([string]$folder, [string]$configSrc) {
  if ($configSrc -notmatch 'Images = \{([^}]*)\}') { throw "Config.Posters.Images no encontrado" }
  $ids = @([regex]::Matches($Matches[1], '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value })
  $xml = New-Object System.Text.StringBuilder
  for ($i = 1; $i -le $ids.Count; $i++) {
    $file = Join-Path $folder "cartel_$i.png"
    # Con el ID puesto, la copia sobra: no engorda el juego publicado.
    if ($ids[$i - 1] -ne "" -or -not (Test-Path $file)) { continue }
    $text = [Carteles]::Convert($file, 480, 640)
    [void]$xml.AppendLine("<Item class=""Folder"" referent=""CARTEL$i""><Properties><string name=""Name"">Cartel_$i</string></Properties>")
    $part = 0
    for ($at = 0; $at -lt $text.Length; $at += 100000) {
      $part++
      $piece = $text.Substring($at, [Math]::Min(100000, $text.Length - $at))
      [void]$xml.AppendLine("<Item class=""StringValue"" referent=""CARTEL${i}_$part""><Properties><string name=""Name"">Parte_$part</string><string name=""Value"">$piece</string></Properties></Item>")
    }
    [void]$xml.AppendLine("</Item>")
  }
  if ($xml.Length -eq 0) { return "" }
  return "<Item class=""Folder"" referent=""CARTELES""><Properties><string name=""Name"">CartelesDatos</string></Properties>$xml</Item>"
}
