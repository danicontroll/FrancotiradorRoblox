<#
    check_luau.ps1

    Comprobacion rapida (heuristica) de los .luau del proyecto:
      - Parentesis, corchetes y llaves equilibrados.
      - Cadenas y comentarios bien cerrados.
      - Bloques (function/if/for/while/repeat ... end/until) equilibrados.

    No sustituye a Studio, pero atrapa el 90% de los errores de tipeo.
    Tambien detecta llamadas a funciones locales declaradas mas abajo y
    valores seguidos sin operador (comillas dobladas).

    Uso: powershell -ExecutionPolicy Bypass -File tools\check_luau.ps1
#>

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$files = Get-ChildItem -Path (Join-Path $root "src") -Recurse -Filter *.luau

function Get-Tokens([string]$text) {
    $tokens = New-Object System.Collections.Generic.List[string]
    # Linea de cada token, en el mismo orden que $tokens.
    $script:tokenLines = New-Object System.Collections.Generic.List[int]
    $i = 0
    $n = $text.Length
    $line = 1

    while ($i -lt $n) {
        $c = $text[$i]
        $next = if ($i + 1 -lt $n) { $text[$i + 1] } else { [char]0 }

        if ($c -eq "`n") { $line++; $i++; continue }
        if ([char]::IsWhiteSpace($c)) { $i++; continue }

        # Comentario (linea o bloque --[[ ... ]])
        if ($c -eq "-" -and $next -eq "-") {
            $i += 2
            if ($i -lt $n -and $text[$i] -eq "[") {
                $j = $i + 1
                while ($j -lt $n -and $text[$j] -eq "=") { $j++ }
                if ($j -lt $n -and $text[$j] -eq "[") {
                    $eqs = $j - $i - 1
                    $close = "]" + ("=" * $eqs) + "]"
                    $end = $text.IndexOf($close, $j + 1)
                    if ($end -lt 0) { throw "Comentario de bloque sin cerrar en linea $line" }
                    $line += ([regex]::Matches($text.Substring($i, $end + $close.Length - $i), "`n")).Count
                    $i = $end + $close.Length
                    continue
                }
            }
            while ($i -lt $n -and $text[$i] -ne "`n") { $i++ }
            continue
        }

        # Cadena larga [[ ... ]] o [=[ ... ]=]
        if ($c -eq "[") {
            $j = $i + 1
            while ($j -lt $n -and $text[$j] -eq "=") { $j++ }
            if ($j -lt $n -and $text[$j] -eq "[") {
                $eqs = $j - $i - 1
                $close = "]" + ("=" * $eqs) + "]"
                $end = $text.IndexOf($close, $j + 1)
                if ($end -lt 0) { throw "Cadena larga sin cerrar en linea $line" }
                $line += ([regex]::Matches($text.Substring($i, $end + $close.Length - $i), "`n")).Count
                $i = $end + $close.Length
                $tokens.Add("<string>")
                $script:tokenLines.Add($line)
                continue
            }
        }

        # Cadenas "..." y '...'
        if ($c -eq '"' -or $c -eq "'") {
            $quote = $c
            $i++
            $closed = $false
            while ($i -lt $n) {
                if ($text[$i] -eq "\") { $i += 2; continue }
                if ($text[$i] -eq "`n") { throw "Cadena sin cerrar en linea $line" }
                if ($text[$i] -eq $quote) { $closed = $true; $i++; break }
                $i++
            }
            if (-not $closed) { throw "Cadena sin cerrar en linea $line" }
            $tokens.Add("<string>")
            $script:tokenLines.Add($line)
            continue
        }

        # Identificadores y palabras clave
        if ([char]::IsLetter($c) -or $c -eq "_") {
            $start = $i
            while ($i -lt $n -and ([char]::IsLetterOrDigit($text[$i]) -or $text[$i] -eq "_")) { $i++ }
            $tokens.Add($text.Substring($start, $i - $start))
            $script:tokenLines.Add($line)
            continue
        }

        # Numeros
        if ([char]::IsDigit($c)) {
            while ($i -lt $n -and ([char]::IsLetterOrDigit($text[$i]) -or $text[$i] -eq "." -or $text[$i] -eq "_")) { $i++ }
            $tokens.Add("<number>")
            $script:tokenLines.Add($line)
            continue
        }

        $tokens.Add([string]$c)
        $script:tokenLines.Add($line)
        $i++
    }

    return $tokens
}

$failed = $false

foreach ($file in $files) {
    $text = [System.IO.File]::ReadAllText($file.FullName)
    $rel = $file.FullName.Substring($root.Length + 1)

    try {
        $tokens = Get-Tokens $text
    } catch {
        Write-Output ("FALLO  {0}: {1}" -f $rel, $_.Exception.Message)
        $failed = $true
        continue
    }

    # En Lua, una funcion local solo existe desde su declaracion en adelante.
    # Llamarla antes compila como global nil y falla en tiempo de ejecucion.
    $localFunctions = @{}
    for ($di = 0; $di -lt $tokens.Count - 3; $di++) {
        if ($tokens[$di] -eq "local" -and $tokens[$di + 1] -eq "function" -and
            $tokens[$di + 2] -notmatch '^[<([{]$') {
            $name = $tokens[$di + 2]
            if (-not $localFunctions.ContainsKey($name)) { $localFunctions[$name] = $di }
        }
        elseif ($tokens[$di] -eq "local" -and $tokens[$di + 2] -eq "=" -and
                $tokens[$di + 3] -eq "function") {
            $name = $tokens[$di + 1]
            if (-not $localFunctions.ContainsKey($name)) { $localFunctions[$name] = $di }
        }
    }

    $stack = New-Object System.Collections.Generic.List[string]
    $blocks = 0
    $problem = $null
    $previous = ""
    $loopHeaderPending = $false

    for ($ti = 0; $ti -lt $tokens.Count; $ti++) {
        $token = $tokens[$ti]

        if ($token -eq "(" -or $token -eq "{" -or $token -eq "[") {
            $stack.Add($token)
        }
        elseif ($token -eq ")" -or $token -eq "}" -or $token -eq "]") {
            if ($stack.Count -eq 0) { $problem = "cierre '$token' sin apertura"; break }
            $open = $stack[$stack.Count - 1]
            $ok = ($token -eq ")" -and $open -eq "(") -or ($token -eq "}" -and $open -eq "{") -or ($token -eq "]" -and $open -eq "[")
            if (-not $ok) { $problem = "se esperaba cerrar '$open' y llego '$token'"; break }
            $stack.RemoveAt($stack.Count - 1)
        }
        elseif ($token -eq "for" -or $token -eq "while") {
            $blocks++
            $loopHeaderPending = $true
        }
        elseif ($token -eq "function" -or $token -eq "repeat") {
            $blocks++
        }
        elseif ($token -eq "do") {
            # "while ... do" y "for ... do" ya se contaron al ver while/for.
            if (-not $loopHeaderPending) { $blocks++ }
            $loopHeaderPending = $false
        }
        elseif ($token -eq "if") {
            # if-expresion (x = if cond then a else b) no lleva end.
            # Va detras de "=", "(", "," o "return".
            if ($previous -notin @("=", "(", ",", "return")) { $blocks++ }
        }
        elseif ($token -eq "end" -or $token -eq "until") {
            $blocks--
            if ($blocks -lt 0) {
                $from = [Math]::Max(0, $ti - 10)
                $problem = "end/until de mas cerca de: " + (($tokens[$from..$ti]) -join " ")
                break
            }
        }

        $previous = $token
    }

    # Un texto o numero seguido de otro valor en la misma linea es un error
    # de sintaxis (por ejemplo, comillas dobladas: ""Model"").
    if (-not $problem) {
        for ($vi = 0; $vi -lt $tokens.Count - 1; $vi++) {
            if ($tokens[$vi] -ne "<string>" -and $tokens[$vi] -ne "<number>") { continue }
            if ($script:tokenLines[$vi] -ne $script:tokenLines[$vi + 1]) { continue }
            $following = $tokens[$vi + 1]
            if ($following -match '^(<string>|<number>|[A-Za-z_]\w*)$' -and
                $following -cnotmatch '^(and|or|then|do|end|else|elseif|until)$') {
                $problem = "falta un operador o sobra una comilla en la linea {0}, antes de '{1}'" -f $script:tokenLines[$vi], $following
                break
            }
        }
    }

    if (-not $problem) {
        for ($ci = 0; $ci -lt $tokens.Count - 1; $ci++) {
            $name = $tokens[$ci]
            if ($localFunctions.ContainsKey($name) -and $tokens[$ci + 1] -eq "(" -and
                $ci -lt $localFunctions[$name]) {
                $problem = "llamada a '$name' antes de su declaracion local (seria global nil)"
                break
            }
        }
    }

    if (-not $problem -and $stack.Count -gt 0) {
        $problem = "quedan abiertos: " + ($stack -join " ")
    }
    if (-not $problem -and $blocks -ne 0) {
        $problem = "bloques desequilibrados (faltan/sobran end): $blocks"
    }

    if ($problem) {
        Write-Output ("FALLO  {0}: {1}" -f $rel, $problem)
        $failed = $true
    } else {
        Write-Output ("OK     {0}" -f $rel)
    }
}

if ($failed) { exit 1 }
