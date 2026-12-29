$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:8080/")
$listener.Start()
Write-Output "Backend REST API & Web Server listening on http://localhost:8080/"

$baseDir = $PSScriptRoot
if ([string]::IsNullOrEmpty($baseDir)) {
    $baseDir = (Get-Location).Path
}
$dataDir = Join-Path $baseDir "data"
if (-not (Test-Path $dataDir)) {
    New-Item -ItemType Directory -Path $dataDir -Force | Out-Null
}

function Helper-ReadJsonFile($fileName) {
    $p = Join-Path $dataDir $fileName
    if (Test-Path -LiteralPath $p) {
        $content = [System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8)
        return $content
    }
    return "[]"
}

function Helper-WriteJsonFile($fileName, $obj) {
    $p = Join-Path $dataDir $fileName
    $json = $obj | ConvertTo-Json -Depth 10
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($p, $json, $utf8NoBom)
}

function Helper-SetProp($obj, [string]$name, $val) {
    if ($null -eq $obj) { return }
    if ($null -eq $obj.PSObject.Properties[$name]) {
        $obj | Add-Member -MemberType NoteProperty -Name $name -Value $val
    } else {
        $obj.$name = $val
    }
}

# Clé serveur si elle est définie, sinon clé publique (accès limité aux tables ouvertes).
$script:SupabaseKey = if ($env:SUPABASE_SECRET_KEY) { $env:SUPABASE_SECRET_KEY.Trim() } else {
    "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InFxaGd4bml6aHhmcWFuc3dqcG1nIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUyOTAzMTAsImV4cCI6MjExMDg2NjMxMH0.PQ9qZ1HrSzq4u7EbOwa3PqTdY5Me9ECzx2MPIeylq-M"
}

function Helper-SupabasePost($table, $obj) {
    try {
        $u = "https://qqhgxnizhxfqanswjpmg.supabase.co/rest/v1/$table"
        $hdrs = @{
            "apikey" = $script:SupabaseKey
            "Authorization" = "Bearer $script:SupabaseKey"
            "Prefer" = "resolution=merge-duplicates"
        }
        $json = @($obj) | ConvertTo-Json -Depth 6
        $b = [System.Text.Encoding]::UTF8.GetBytes($json)

        $req = [System.Net.HttpWebRequest]::Create($u)
        $req.Method = "POST"
        $req.ContentType = "application/json; charset=utf-8"
        $req.Timeout = 2000
        foreach ($k in $hdrs.Keys) {
            $req.Headers.Add($k, $hdrs[$k])
        }
        $req.ContentLength = $b.Length
        $st = $req.GetRequestStream()
        $st.Write($b, 0, $b.Length)
        $st.Close()
        $res = $req.GetResponse()
        $res.Close()
    } catch {}
}

function Helper-SupabasePatch($tableQuery, $obj) {
    try {
        $u = "https://qqhgxnizhxfqanswjpmg.supabase.co/rest/v1/$tableQuery"
        $json = $obj | ConvertTo-Json -Depth 6
        $b = [System.Text.Encoding]::UTF8.GetBytes($json)
        $req = [System.Net.HttpWebRequest]::Create($u)
        $req.Method = "PATCH"
        $req.ContentType = "application/json; charset=utf-8"
        $req.Timeout = 3000
        $req.Headers.Add("apikey", $script:SupabaseKey)
        $req.Headers.Add("Authorization", "Bearer $script:SupabaseKey")
        $req.ContentLength = $b.Length
        $st = $req.GetRequestStream()
        $st.Write($b, 0, $b.Length)
        $st.Close()
        $res = $req.GetResponse()
        $res.Close()
    } catch {}
}

function Helper-SupabaseDelete($tableQuery) {
    try {
        $u = "https://qqhgxnizhxfqanswjpmg.supabase.co/rest/v1/$tableQuery"
        $req = [System.Net.HttpWebRequest]::Create($u)
        $req.Method = "DELETE"
        $req.Timeout = 3000
        $req.Headers.Add("apikey", $script:SupabaseKey)
        $req.Headers.Add("Authorization", "Bearer $script:SupabaseKey")
        $res = $req.GetResponse()
        $res.Close()
    } catch {}
}

function Helper-SupabaseGet($tableQuery) {
    try {
        $u = "https://qqhgxnizhxfqanswjpmg.supabase.co/rest/v1/$tableQuery"
        $req = [System.Net.HttpWebRequest]::Create($u)
        $req.Method = "GET"
        $req.Timeout = 5000
        $req.Headers.Add("apikey", $script:SupabaseKey)
        $req.Headers.Add("Authorization", "Bearer $script:SupabaseKey")
        $res = $req.GetResponse()
        $sr = New-Object System.IO.StreamReader($res.GetResponseStream(), [System.Text.Encoding]::UTF8)
        $txt = $sr.ReadToEnd()
        $sr.Close()
        $res.Close()
        if ([string]::IsNullOrWhiteSpace($txt)) { return @() }
        return ($txt | ConvertFrom-Json)
    } catch {
        return $null
    }
}

function Helper-SupabasePostReturn($tableQuery, $obj, $prefer = "return=representation") {
    try {
        $u = "https://qqhgxnizhxfqanswjpmg.supabase.co/rest/v1/$tableQuery"
        $json = @($obj) | ConvertTo-Json -Depth 6
        $b = [System.Text.Encoding]::UTF8.GetBytes($json)
        $req = [System.Net.HttpWebRequest]::Create($u)
        $req.Method = "POST"
        $req.ContentType = "application/json; charset=utf-8"
        $req.Timeout = 5000
        $req.Headers.Add("apikey", $script:SupabaseKey)
        $req.Headers.Add("Authorization", "Bearer $script:SupabaseKey")
        $req.Headers.Add("Prefer", $prefer)
        $req.ContentLength = $b.Length
        $st = $req.GetRequestStream()
        $st.Write($b, 0, $b.Length)
        $st.Close()
        $res = $req.GetResponse()
        $sr = New-Object System.IO.StreamReader($res.GetResponseStream(), [System.Text.Encoding]::UTF8)
        $txt = $sr.ReadToEnd()
        $sr.Close()
        $res.Close()
        if ([string]::IsNullOrWhiteSpace($txt)) { return $null }
        return ($txt | ConvertFrom-Json)
    } catch {
        return $null
    }
}

# ----------------- MOTEUR RECHERCHE VOCALE & LEXIQUE (§4 - Compilé C# ultra-rapide) -----------------
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Text.RegularExpressions;

public static class DifonseVoiceFast {
    public static double LevenshteinSim(string a, string b) {
        if (string.IsNullOrEmpty(a) || string.IsNullOrEmpty(b)) return 0.0;
        if (a == b) return 1.0;
        int m = a.Length, n = b.Length;
        int maxLen = Math.Max(m, n);
        if (Math.Abs(m - n) / (double)maxLen > 0.65) return 0.0;
        int[] prev = new int[n + 1];
        int[] curr = new int[n + 1];
        for (int j = 0; j <= n; j++) prev[j] = j;
        for (int i = 1; i <= m; i++) {
            curr[0] = i;
            char ca = a[i - 1];
            for (int j = 1; j <= n; j++) {
                int cost = (ca == b[j - 1]) ? 0 : 1;
                int d = prev[j] + 1;
                int ins = curr[j - 1] + 1;
                int sub = prev[j - 1] + cost;
                curr[j] = Math.Min(d, Math.Min(ins, sub));
            }
            int[] tmp = prev; prev = curr; curr = tmp;
        }
        return Math.Max(0.0, 1.0 - (prev[n] / (double)maxLen));
    }

    public static double TrigramSim(string a, string b) {
        if (string.IsNullOrEmpty(a) || string.IsNullOrEmpty(b)) return 0.0;
        if (a == b) return 1.0;
        string pa = "  " + a + " ";
        string pb = "  " + b + " ";
        var sa = new HashSet<string>();
        var sb = new HashSet<string>();
        for (int i = 0; i <= pa.Length - 3; i++) sa.Add(pa.Substring(i, 3));
        for (int i = 0; i <= pb.Length - 3; i++) sb.Add(pb.Substring(i, 3));
        int inter = 0;
        foreach (var t in sa) if (sb.Contains(t)) inter++;
        return (2.0 * inter) / (double)(sa.Count + sb.Count);
    }

    public static string Phonex(string s) {
        if (string.IsNullOrWhiteSpace(s)) return "";
        var words = s.Split(new char[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
        for (int i = 0; i < words.Length; i++) {
            string w = words[i];
            if (Regex.IsMatch(w, @"^\d+$")) continue;
            string p = w;
            p = p.Replace("kh", "k").Replace("x", "k").Replace("ph", "f").Replace("qu", "k");
            p = Regex.Replace(p, @"gu([eiy])", "g$1");
            p = Regex.Replace(p, @"c([eiy])", "s$1");
            p = p.Replace("c", "k");
            p = Regex.Replace(p, @"ch|sh", "X");
            p = Regex.Replace(p, @"eau|au", "o");
            p = p.Replace("ou", "u");
            p = Regex.Replace(p, @"ai|ei|er$|et$", "e");
            p = Regex.Replace(p, @"an|am|en|em", "A");
            p = Regex.Replace(p, @"on|om", "O");
            p = Regex.Replace(p, @"in|im|ain|ein|yn|ym", "I");
            p = Regex.Replace(p, @"ng$", "n");
            p = p.Replace("y", "i").Replace("w", "v").Replace("z", "s").Replace("h", "");
            p = Regex.Replace(p, @"(.)\1+", "$1");
            if (p.Length > 3) p = Regex.Replace(p, @"[estxd]$", "");
            words[i] = p;
        }
        return string.Join(" ", words);
    }

    public static double ScoreVariant(string vNorm, string vNoStop, string fullNorm, string noStopNorm, string[] fullNgrams, int[] fullCounts, string[] noStopNgrams, int[] noStopCounts) {
        if (string.IsNullOrEmpty(vNorm)) return 0.0;
        if ((" " + fullNorm + " ").Contains(" " + vNorm + " ")) return 1.0;
        if (!string.IsNullOrEmpty(vNoStop) && vNoStop.Length >= 3 && (" " + noStopNorm + " ").Contains(" " + vNoStop + " ")) return 1.0;

        string target = string.IsNullOrEmpty(vNoStop) ? vNorm : vNoStop;
        if (target.Length <= 3) return 0.0;
        int vW = vNorm.Split(new char[] { ' ' }, StringSplitOptions.RemoveEmptyEntries).Length;
        int tW = target.Split(new char[] { ' ' }, StringSplitOptions.RemoveEmptyEntries).Length;
        string targetPhon = null;
        double best = 0.0;

        for (int pass = 0; pass < 2; pass++) {
            string[] arr = (pass == 0) ? fullNgrams : noStopNgrams;
            int[] cnts = (pass == 0) ? fullCounts : noStopCounts;
            if (arr == null) continue;
            for (int i = 0; i < arr.Length; i++) {
                int wc = cnts[i];
                if (Math.Abs(wc - tW) > 1 && Math.Abs(wc - vW) > 1) continue;
                string ng = arr[i];
                if (ng.Length <= 3) continue;
                double lev = LevenshteinSim(ng, target);
                if (target.Length <= 5 && lev < 0.75) continue;
                if (lev < 0.42) continue;
                double tri = TrigramSim(ng, target);
                double comb = Math.Max(lev, 0.55 * lev + 0.45 * tri);
                if (comb >= 0.52) {
                    if (targetPhon == null) targetPhon = Phonex(target);
                    string ngPhon = Phonex(ng);
                    if (!string.IsNullOrEmpty(ngPhon) && !string.IsNullOrEmpty(targetPhon)) {
                        if (ngPhon == targetPhon) {
                            comb = Math.Min(0.96, Math.Max(comb + 0.14, 0.88));
                        } else {
                            double pSim = LevenshteinSim(ngPhon, targetPhon);
                            if (pSim >= 0.82) comb = Math.Min(0.94, comb + 0.08);
                        }
                    }
                }
                if (comb > best) best = comb;
            }
        }
        return Math.Round(best, 4);
    }
}
"@

$script:VoiceDatasetCache = $null
$script:VoiceDatasetCacheAt = [DateTime]::MinValue

$script:FrenchStopwords = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($sw in @('le','la','les','l','de','du','des','d','un','une','pour','mon','ma','mes','ton','ta','tes','son','sa','ses','notre','votre','sur','avec','dans','au','aux','en','et','ou','a','je','j','tu','il','elle','on','nous','vous','veux','voudrais','cherche','besoin','faut','me','moi','svp','sil','plait','merci','bonjour','bonsoir','salut','voiture','vehicule','auto','piece','pieces','avant','arriere','gauche','droit','droite','cote','cotes','est','ce','que','qui','y')) {
    [void]$script:FrenchStopwords.Add($sw)
}
$script:WolofFillers = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($wf in @('dama','soxla','sokhla','sohla','begg','beug','bugg','naa','ci','bi','yi','gi','ji','mi','si','wi','bu','yu','gu','ju','mu','su','wu','sama','sa','ak','ngir','ndax','am','ngen','benn','nyaar','salam','malekum','assalamu','alaykum','nanga','def','maa','ngi','wut','di','oto','woto','dafa','toj','dee','jeex','jex','baxul','baaxul','laa','la','ma','ko','amna','fii','waaw','waw','jox','may','maay','damay')) {
    [void]$script:WolofFillers.Add($wf)
}

function Voice-StripDiacritics([string]$str) {
    if ([string]::IsNullOrEmpty($str)) { return "" }
    $str = $str.ToLowerInvariant().Replace([char]0x014B, 'n')
    $norm = $str.Normalize([System.Text.NormalizationForm]::FormD)
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $norm.ToCharArray()) {
        if ([System.Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne [System.Globalization.UnicodeCategory]::NonSpacingMark) {
            [void]$sb.Append($ch)
        }
    }
    return $sb.ToString()
}

function Voice-ParseUnder100([string[]]$toks) {
    if ($null -eq $toks -or $toks.Length -eq 0) { return $null }
    $units = @{ zero=0; un=1; une=1; deux=2; trois=3; quatre=4; cinq=5; six=6; sept=7; huit=8; neuf=9; dix=10; onze=11; douze=12; treize=13; quatorze=14; quinze=15; seize=16 }
    $tens = @{ vingt=20; trente=30; quarante=40; cinquante=50; soixante=60; septante=70; huitante=80; nonante=90 }
    $total = 0; $i = 0
    while ($i -lt $toks.Length) {
        $t = $toks[$i]
        if ($t -eq 'et') { $i++; continue }
        if ($t -eq 'quatre' -and ($i + 1) -lt $toks.Length -and ($toks[$i+1] -eq 'vingt' -or $toks[$i+1] -eq 'vingts')) { $total += 80; $i += 2; continue }
        if ($t -eq 'dix' -and ($i + 1) -lt $toks.Length -and ($toks[$i+1] -eq 'sept' -or $toks[$i+1] -eq 'huit' -or $toks[$i+1] -eq 'neuf')) { $total += 10 + $units[$toks[$i+1]]; $i += 2; continue }
        if ($tens.ContainsKey($t)) { $total += $tens[$t]; $i++; continue }
        if ($units.ContainsKey($t)) { $total += $units[$t]; $i++; continue }
        return $null
    }
    return $total
}

function Voice-NormalizeText([string]$text) {
    $s = Voice-StripDiacritics $text
    $s = ($s -replace "['’\-]", " ") -replace "[^a-z0-9\s]", " "
    $s = ($s -replace "\s+", " ").Trim()
    if ([string]::IsNullOrEmpty($s)) { return "" }
    # Conversion des années parlées en wolof (ñaari junni = 2000)
    $s = $s -replace '\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+(naar|nyaar|niar)\s+fukk\s+ak\s+juroom\b', '2025'
    $s = $s -replace '\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+(naar|nyaar|niar)\s+fukk\b', '2020'
    $s = $s -replace '\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\s+ak\s+juroom\b', '2015'
    $s = $s -replace '\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\s+ak\s+(naar|nyaar)\b', '2012'
    $s = $s -replace '\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\b', '2010'
    $words = $s.Split(' ')
    $out = New-Object System.Collections.ArrayList
    $i = 0
    while ($i -lt $words.Length) {
        if ($words[$i] -eq 'deux' -and ($i + 1) -lt $words.Length -and ($words[$i+1] -eq 'mille' -or $words[$i+1] -eq 'mil')) {
            $consumed = 2; $subVal = 0
            for ($len = 4; $len -ge 1; $len--) {
                if (($i + 2 + $len) -le $words.Length) {
                    $slice = $words[($i + 2)..($i + 1 + $len)]
                    $cand = Voice-ParseUnder100 $slice
                    if ($null -ne $cand -and $cand -le 35) { $subVal = $cand; $consumed = 2 + $len; break }
                }
            }
            [void]$out.Add([string](2000 + $subVal))
            $i += $consumed; continue
        }
        if (($words[$i] -eq 'mille' -or $words[$i] -eq 'mil') -and ($i + 2) -lt $words.Length -and $words[$i+1] -eq 'neuf' -and ($words[$i+2] -eq 'cent' -or $words[$i+2] -eq 'cents')) {
            $consumed = 3; $subVal = 0
            for ($len = 5; $len -ge 1; $len--) {
                if (($i + 3 + $len) -le $words.Length) {
                    $slice = $words[($i + 3)..($i + 2 + $len)]
                    $cand = Voice-ParseUnder100 $slice
                    if ($null -ne $cand -and $cand -le 99) { $subVal = $cand; $consumed = 3 + $len; break }
                }
            }
            [void]$out.Add([string](1900 + $subVal))
            $i += $consumed; continue
        }
        [void]$out.Add($words[$i])
        $i++
    }
    return ($out -join ' ').Trim()
}

function Voice-StripStopwords([string]$norm) {
    if ([string]::IsNullOrWhiteSpace($norm)) { return "" }
    $kept = @($norm.Split(' ') | Where-Object { $_ -and -not $script:FrenchStopwords.Contains($_) -and -not $script:WolofFillers.Contains($_) })
    return ($kept -join ' ').Trim()
}

function Voice-FrenchPhonex([string]$text) {
    $s = (Voice-StripDiacritics $text) -replace "[^a-z0-9\s]", " "
    $s = ($s -replace "\s+", " ").Trim()
    if ([string]::IsNullOrEmpty($s)) { return "" }
    $mapped = foreach ($w in $s.Split(' ')) {
        if ($w -match '^\d+$') { $w; continue }
        $p = $w -replace 'ph','f' -replace 'qu','k' -replace 'gu([eiy])','g$1' -replace 'c([eiy])','s$1' -replace 'c','k' -replace 'ch|sh','X' -replace 'eau|au','o' -replace 'ou','u' -replace 'ai|ei|er$|et$','e' -replace 'an|am|en|em','A' -replace 'on|om','O' -replace 'in|im|ain|ein|yn|ym','I' -replace 'y','i' -replace 'w','v' -replace 'z','s' -replace 'h','' -replace '(.)\1+','$1'
        if ($p.Length -gt 3) { $p = $p -replace '[estxd]$','' }
        $p
    }
    return ($mapped -join ' ')
}

function Voice-LevenshteinSim([string]$a, [string]$b) {
    if ([string]::IsNullOrEmpty($a) -or [string]::IsNullOrEmpty($b)) { return 0.0 }
    if ($a -eq $b) { return 1.0 }
    $m = $a.Length; $n = $b.Length
    $maxLen = [Math]::Max($m, $n)
    if ([Math]::Abs($m - $n) / [double]$maxLen -gt 0.65) { return 0.0 }
    $prev = New-Object int[] ($n + 1)
    $curr = New-Object int[] ($n + 1)
    for ($j = 0; $j -le $n; $j++) { $prev[$j] = $j }
    for ($i = 1; $i -le $m; $i++) {
        $curr[0] = $i
        $ca = $a[$i - 1]
        for ($j = 1; $j -le $n; $j++) {
            $cost = if ($ca -eq $b[$j - 1]) { 0 } else { 1 }
            $d1 = $prev[$j] + 1
            $d2 = $curr[$j - 1] + 1
            $d3 = $prev[$j - 1] + $cost
            $curr[$j] = [Math]::Min($d1, [Math]::Min($d2, $d3))
        }
        $tmp = $prev; $prev = $curr; $curr = $tmp
    }
    return [Math]::Max(0.0, 1.0 - ($prev[$n] / [double]$maxLen))
}

function Voice-TrigramSim([string]$a, [string]$b) {
    if ([string]::IsNullOrEmpty($a) -or [string]::IsNullOrEmpty($b)) { return 0.0 }
    if ($a -eq $b) { return 1.0 }
    $pa = "  $a "; $pb = "  $b "
    $sa = New-Object 'System.Collections.Generic.HashSet[string]'
    $sb = New-Object 'System.Collections.Generic.HashSet[string]'
    for ($i = 0; $i -le ($pa.Length - 3); $i++) { [void]$sa.Add($pa.Substring($i, 3)) }
    for ($i = 0; $i -le ($pb.Length - 3); $i++) { [void]$sb.Add($pb.Substring($i, 3)) }
    $inter = 0
    foreach ($t in $sa) { if ($sb.Contains($t)) { $inter++ } }
    return (2.0 * $inter) / [double]($sa.Count + $sb.Count)
}

function Voice-HasPhrase([string]$hay, [string]$needle) {
    if ([string]::IsNullOrEmpty($hay) -or [string]::IsNullOrEmpty($needle)) { return $false }
    return (" $hay ").Contains(" $needle ")
}

function Voice-BuildNgramsArrays([string[]]$words, [int]$maxN) {
    $texts = New-Object 'System.Collections.Generic.List[string]'
    $counts = New-Object 'System.Collections.Generic.List[int]'
    $limit = [Math]::Min($maxN, $words.Length)
    for ($len = 1; $len -le $limit; $len++) {
        for ($i = 0; $i -le ($words.Length - $len); $i++) {
            $texts.Add(($words[$i..($i + $len - 1)] -join ' '))
            $counts.Add($len)
        }
    }
    return [PSCustomObject]@{ texts = $texts.ToArray(); counts = $counts.ToArray() }
}

function Voice-LoadDataset([bool]$forceRefresh = $false) {
    if (-not $forceRefresh -and $null -ne $script:VoiceDatasetCache -and ([DateTime]::UtcNow - $script:VoiceDatasetCacheAt).TotalSeconds -lt 25) {
        return $script:VoiceDatasetCache
    }
    $terms = Helper-SupabaseGet "part_terms?select=*&order=code.asc"
    $vars = Helper-SupabaseGet "part_term_variants?select=*&order=hits.desc&limit=5000"
    $vehs = Helper-SupabaseGet "vehicle_models?select=*&order=brand.asc"
    $sets = Helper-SupabaseGet "voice_settings?select=*&id=eq.default"

    $settings = [PSCustomObject]@{ id = 'default'; threshold_high = 0.85; threshold_medium = 0.60; audio_retention_days = 90; asr_mode = 'simulated' }
    if ($sets -and @($sets).Count -gt 0) { $settings = @($sets)[0] }

    $partTermsOut = @()
    if ($terms -and @($terms).Count -gt 0) {
        $varMap = @{}
        foreach ($v in @($vars)) {
            $k = [string]$v.part_term_id
            if (-not $varMap.ContainsKey($k)) { $varMap[$k] = New-Object System.Collections.ArrayList }
            [void]$varMap[$k].Add($v)
        }
        foreach ($t in @($terms)) {
            $k = [string]$t.id
            $vList = if ($varMap.ContainsKey($k)) { @($varMap[$k]) } else { @() }
            Helper-SetProp $t "variants" $vList
            $partTermsOut += $t
        }
    } else {
        $lexRaw = Helper-ReadJsonFile "lexicon.json"
        if ($lexRaw -and $lexRaw -ne "[]") {
            $lexObj = $lexRaw | ConvertFrom-Json
            if ($lexObj.partTerms) { $partTermsOut = @($lexObj.partTerms) }
            if (-not $vehs -and $lexObj.vehicleModels) { $vehs = @($lexObj.vehicleModels) }
        }
    }
    if (-not $vehs) { $vehs = @() }
    $ds = [PSCustomObject]@{ partTerms = $partTermsOut; vehicleModels = @($vehs); settings = $settings }
    $script:VoiceDatasetCache = $ds
    $script:VoiceDatasetCacheAt = [DateTime]::UtcNow
    return $ds
}

function Voice-ExtractCriteria([string]$rawTranscript, $partTerms, $vehicleModels, [double]$thHigh = 0.85, [double]$thMed = 0.60) {
    $fullNorm = Voice-NormalizeText $rawTranscript
    $noStopNorm = Voice-StripStopwords $fullNorm
    $fullWords = if ($fullNorm) { @($fullNorm.Split(' ') | Where-Object { $_ }) } else { @() }
    $noStopWords = if ($noStopNorm) { @($noStopNorm.Split(' ') | Where-Object { $_ }) } else { @() }
    $fullNg = Voice-BuildNgramsArrays $fullWords 5
    $noStopNg = Voice-BuildNgramsArrays $noStopWords 5

    # Année
    $detectedYear = $null
    if ($fullNorm -match '\b(19[89]\d|20[0-2]\d|2030)\b') {
        $detectedYear = [int]$Matches[1]
    }

    # Véhicule
    $bestVeh = [PSCustomObject]@{ brand = $null; model = $null; year = $detectedYear; score = 0.0; matchedText = "" }
    foreach ($vm in @($vehicleModels)) {
        if ($vm.is_active -eq $false) { continue }
        $brand = [string]$vm.brand
        $model = [string]$vm.model
        $rawVars = if ($vm.variants -is [string]) { @($vm.variants.Split('|') | ForEach-Object { $_.Trim() } | Where-Object { $_ }) } else { @($vm.variants) }
        $allVars = @("$brand $model".Trim(), $model) + $rawVars
        foreach ($v in $allVars) {
            $vn = Voice-NormalizeText $v
            if ([string]::IsNullOrEmpty($vn) -or $vn.Length -lt 2) { continue }
            $sc = 0.0
            if ($vn -match '^\d{2,4}$') {
                $sc = if (Voice-HasPhrase $fullNorm $vn) { 1.0 } else { 0.0 }
            } else {
                $sc = [DifonseVoiceFast]::ScoreVariant($vn, $vn, $fullNorm, $noStopNorm, $fullNg.texts, $fullNg.counts, $noStopNg.texts, $noStopNg.counts)
            }
            $rank = $sc + (($vn.Split(' ').Count) * 0.005)
            $bestRank = $bestVeh.score + $(if ($bestVeh.matchedText) { ($bestVeh.matchedText.Split(' ').Count) * 0.005 } else { 0.0 })
            if ($sc -ge 0.72 -and $rank -gt $bestRank) {
                $bestVeh = [PSCustomObject]@{ brand = $brand; model = $model; year = $detectedYear; score = [Math]::Round([Math]::Min(1.0, $sc), 2); matchedText = $vn }
            }
        }
    }

    # Pièces
    $termMatches = New-Object System.Collections.ArrayList
    foreach ($term in @($partTerms)) {
        if ($term.is_active -eq $false) { continue }
        $canonical = if ($term.canonical_name) { [string]$term.canonical_name } else { [string]$term.canonicalName }
        $cands = New-Object System.Collections.ArrayList
        [void]$cands.Add([PSCustomObject]@{ id = $null; text = $canonical; normalized = (Voice-NormalizeText $canonical); status = 'VALIDEE' })
        foreach ($v in @($term.variants)) {
            if (-not $v.status -or $v.status -eq 'VALIDEE') { [void]$cands.Add($v) }
        }
        $bestScore = 0.0; $bestVar = $null; $bestWLen = 0; $bestCLen = 0
        foreach ($v in $cands) {
            $vNorm = if ($v.normalized) { [string]$v.normalized } else { Voice-NormalizeText ([string]$v.text) }
            if ([string]::IsNullOrEmpty($vNorm) -or $vNorm.Length -lt 2) { continue }
            $vNoStop = Voice-StripStopwords $vNorm
            $sc = [DifonseVoiceFast]::ScoreVariant($vNorm, $vNoStop, $fullNorm, $noStopNorm, $fullNg.texts, $fullNg.counts, $noStopNg.texts, $noStopNg.counts)
            $wLen = ($vNorm.Split(' ') | Where-Object { $_ }).Count
            $cLen = $vNorm.Length
            $isBetter = ($sc -gt ($bestScore + 0.015)) -or (([Math]::Abs($sc - $bestScore) -le 0.015) -and ($wLen -gt $bestWLen -or ($wLen -eq $bestWLen -and $cLen -gt $bestCLen)))
            if ($sc -gt 0 -and $isBetter) {
                $bestScore = $sc; $bestVar = $v; $bestWLen = $wLen; $bestCLen = $cLen
            }
        }
        if ($bestScore -ge 0.45) {
            [void]$termMatches.Add([PSCustomObject]@{
                id = $term.id
                code = $term.code
                categoryId = if ($term.category_id) { $term.category_id } else { $term.categoryId }
                label = $canonical
                score = [Math]::Round([Math]::Min(1.0, $bestScore), 2)
                matchedVariantId = if ($bestVar) { $bestVar.id } else { $null }
                matchedVariantText = if ($bestVar) { [string]$bestVar.text } else { $canonical }
                matchedWordCount = $bestWLen
                matchedCharCount = $bestCLen
            })
        }
    }

    $sortedMatches = @($termMatches | Sort-Object -Property @{Expression={ [Math]::Round($_.score / 0.02) * 0.02 }; Descending=$true}, @{Expression='matchedWordCount'; Descending=$true}, @{Expression='matchedCharCount'; Descending=$true})
    $topPart = if ($sortedMatches.Count -gt 0) { $sortedMatches[0] } else { $null }
    $partScore = if ($topPart) { [double]$topPart.score } else { 0.0 }

    $decision = "FAILED"
    if ($partScore -ge $thHigh) { $decision = "CONFIRMED" }
    elseif ($partScore -ge $thMed) { $decision = "AMBIGUOUS" }

    $matchedWords = New-Object 'System.Collections.Generic.HashSet[string]'
    if ($topPart -and $partScore -ge $thMed -and $topPart.matchedVariantText) {
        foreach ($w in (Voice-NormalizeText $topPart.matchedVariantText).Split(' ')) { [void]$matchedWords.Add($w) }
    }
    if ($bestVeh.matchedText) {
        foreach ($w in $bestVeh.matchedText.Split(' ')) { [void]$matchedWords.Add($w) }
    }
    if ($detectedYear) { [void]$matchedWords.Add([string]$detectedYear) }

    $unrec = @($noStopWords | Where-Object { $_.Length -ge 3 -and -not $script:WolofFillers.Contains($_) -and -not $matchedWords.Contains($_) -and $_ -notmatch '^\d+$' })
    $alts = @($sortedMatches | Select-Object -First 3 | ForEach-Object { [PSCustomObject]@{ id=$_.id; code=$_.code; label=$_.label; score=$_.score; categoryId=$_.categoryId } })

    return [PSCustomObject]@{
        normalizedTranscript = $fullNorm
        decision = $decision
        confidence = $partScore
        thresholds = [PSCustomObject]@{ high = $thHigh; medium = $thMed }
        part = if ($topPart -and $partScore -ge $thMed) {
            [PSCustomObject]@{
                id = $topPart.id; code = $topPart.code; categoryId = $topPart.categoryId; label = $topPart.label; score = $topPart.score; matchedVariantId = $topPart.matchedVariantId; matchedVariantText = $topPart.matchedVariantText
            }
        } else { $null }
        vehicle = [PSCustomObject]@{ brand = $bestVeh.brand; model = $bestVeh.model; year = $detectedYear; score = $bestVeh.score }
        alternatives = $alts
        unrecognizedTokens = $unrec
    }
}

function Helper-SyncUserProfileToSupabase($u) {
    if ($null -eq $u) { return }
    $ph = if ($u.phone) { $u.phone } else { "" }
    if ([string]::IsNullOrWhiteSpace($ph)) { return }

    try {
        $fn = if ($u.firstName) { $u.firstName } elseif ($u.name) { ($u.name -split ' ')[0] } else { "Utilisateur" }
        $ln = if ($u.lastName) { $u.lastName } elseif ($u.name) { (($u.name -split ' ') | Select-Object -Skip 1) -join ' ' } else { "Difonsé" }
        $org = if ($u.shopName) { $u.shopName } elseif ($u.garageName) { $u.garageName } elseif ($u.organization) { $u.organization } else { "" }
        $hub = if ($u.location) { $u.location } elseif ($u.hub) { $u.hub } else { "Dakar" }
        $addr = if ($u.address) { $u.address } elseif ($u.deliveryAddress) { $u.deliveryAddress } else { $null }
        $gpsVal = if ($u.gps -is [string]) { $u.gps } elseif ($u.gps) { ($u.gps | ConvertTo-Json -Compress) } elseif ($u.deliveryGps) { ($u.deliveryGps | ConvertTo-Json -Compress) } else { $null }
        $role = if ($u.role) { $u.role } else { "buyer" }
        $score = if ($u.solvencyScore) { [int]$u.solvencyScore } else { 98 }
        $status = if ($u.solvencyStatus) { $u.solvencyStatus } elseif ($role -eq "seller") { "Vendeur Certifié" } else { "Solvable Vérifié" }

        $row = @{
            phone = $ph
            first_name = $fn
            last_name = $ln
            role = $role
            organization = $org
            hub = $hub
            address = $addr
            gps = $gpsVal
            solvency_score = $score
            solvency_status = $status
            last_login = [DateTime]::UtcNow.ToString("o")
        }
        # Champs absents : ne pas les envoyer, sinon l'upsert effacerait la valeur existante.
        if ($u.vendorCode) { $row.vendor_code = $u.vendorCode }
        if ($u.email) { $row.email = $u.email }
        if ($null -ne $u.availableBalance) { $row.available_balance = [int]$u.availableBalance }
        if ($null -ne $u.totalSales) { $row.total_sales = [int]$u.totalSales }
        Helper-SupabasePost "profiles?on_conflict=phone" $row

        Helper-SupabasePost "user_connections" @{
            first_name = $fn
            last_name = $ln
            phone = $ph
            role = $role
            organization = $org
            hub = $hub
            solvency_score = $score
            user_agent = "PowerShell Server"
            connected_at = [DateTime]::UtcNow.ToString("o")
        }
    } catch {}
}

function Helper-NotifyBothParties($ord, [string]$eventType, [string]$reason = "", [string]$cancelledBy = "admin", [string]$buyerEmail = "") {
    if ($null -eq $ord) { return }
    $oid = [string]$ord.id
    $part = if ($ord.partName) { [string]$ord.partName } else { "Pièce Auto" }
    $total = [int]$ord.totalPaid
    $vNet = if ($null -ne $ord.vendorNetPrice) { [int]$ord.vendorNetPrice } else { [int]$ord.vendorBankPrice }
    $prov = if ($ord.provider) { [string]$ord.provider } else { "Wave" }
    $pk = if ($ord.pickupCode) { [string]$ord.pickupCode } else { "PK" }

    $bSub = ""; $bMsg = ""; $sSub = ""; $sMsg = ""
    switch ($eventType) {
        "ORDER_PLACED" {
            $bSub = "Commande $oid confirmée"
            $bMsg = "Votre commande $oid ($part · $total FCFA) est confirmée. Livraison en préparation avec garantie 48H."
            $sSub = "Nouvelle vente $oid !"
            $sMsg = "Nouvelle commande payée $oid pour « $part » ($vNet FCFA net). Code retrait coursier : $pk."
        }
        "ORDER_ADVANCE" {
            $bSub = "Commande $oid en livraison (Essai 48H)"
            $bMsg = "Votre pièce « $part » ($oid) a été remise au coursier. Votre délai d'essai atelier 48H est activé."
            $sSub = "Remise coursier validée · $oid"
            $sMsg = "Remise confirmée au coursier pour $oid (« $part »). L'acheteur dispose de 48H d'essai."
        }
        "ORDER_CONFIRMED" {
            $bSub = "Commande $oid validée conforme"
            $bMsg = "Merci ! La conformité de votre pièce « $part » ($oid) est validée. Transaction clôturée."
            $sSub = "Transaction $oid clôturée conforme (OK)"
            $sMsg = "Conformité validée pour « $part » ($oid). Vente définitivement clôturée ($vNet FCFA net)."
        }
        "ORDER_RETURNED" {
            $bSub = "Retour & remboursement $oid exécuté"
            $bMsg = "Retour validé sous garantie 48H pour $oid (« $part »). Remboursement de $total FCFA via $prov." + $(if ($reason) { " Motif : $reason" } else { "" })
            $sSub = "Retour pièce sous garantie 48H · $oid"
            $sMsg = "La pièce « $part » ($oid) est retournée sous garantie 48H par le coursier." + $(if ($reason) { " Motif : $reason" } else { "" })
        }
        "ORDER_CANCELLED" {
            $whoB = if ($cancelledBy -eq "buyer") { " à votre demande" } else { " par Difonsé" }
            $whoS = if ($cancelledBy -eq "buyer") { " par l'acheteur" } else { " par l'administration" }
            $bSub = "Commande $oid annulée · Remboursement"
            $bMsg = "Votre commande $oid (« $part ») a été annulée$whoB. Remboursement intégral de $total FCFA via $prov." + $(if ($reason) { " Motif : $reason" } else { "" })
            $sSub = "Commande $oid annulée"
            $sMsg = "La commande $oid (« $part ») a été annulée$whoS." + $(if ($reason) { " Motif : $reason" } else { "" }) + " Ne remettez pas la pièce au coursier."
        }
        default { return }
    }

    $nowIso = [DateTime]::UtcNow.ToString("o")
    Helper-SupabasePost "notifications" @{
        order_id = $oid; recipient_role = "buyer"; recipient_name = ([string]$ord.clientName); recipient_phone = ([string]$ord.clientPhone); recipient_email = $buyerEmail; vendor_code = $null; channel = "in_app_sms"; subject = $bSub; message = $bMsg; status = "SENT"; is_read = $false; created_at = $nowIso
    }
    Helper-SupabasePost "notifications" @{
        order_id = $oid; recipient_role = "seller"; recipient_name = ([string]$ord.vendorName); recipient_phone = ([string]$ord.vendorPhone); recipient_email = ""; vendor_code = ([string]$ord.vendorCode); channel = "in_app_sms"; subject = $sSub; message = $sMsg; status = "SENT"; is_read = $false; created_at = $nowIso
    }
}

function Helper-MapSupaOrder($o) {
    return [PSCustomObject]@{
        id = $o.id; productId = $o.product_id; partName = $o.part_name
        clientFirstName = $o.client_first_name; clientLastName = $o.client_last_name; clientName = $o.client_name; clientPhone = $o.client_phone
        deliveryAddress = $o.delivery_address; deliveryNotes = $o.delivery_notes; deliveryGps = $o.delivery_gps
        solvencyScore = $o.solvency_score; solvencyStatus = $o.solvency_status
        vendorId = $o.vendor_id; vendorName = $o.vendor_name; vendorCode = $o.vendor_code; vendorShopLocation = $o.vendor_shop_location; vendorPhone = $o.vendor_phone
        provider = if ($o.payment_provider) { $o.payment_provider } else { "Wave" }
        vendorBankPrice = [int]$o.vendor_bank_price; vendorNetPrice = [int]$o.vendor_net_price; commission = [int]$o.commission; platformRetainer = [int]$o.platform_retainer; totalPaid = [int]$o.total_paid
        pickupCode = $o.pickup_code; step = [int]$o.step; stepLabel = $o.step_label; vendorPaymentStatus = $o.vendor_payment_status; actionRequired = $o.action_required; timeline = $o.timeline; createdAt = $o.created_at
    }
}

function Helper-GetOrdersAuthoritative {
    $dbOrds = Helper-SupabaseGet "orders?select=*&order=created_at.desc"
    if ($null -ne $dbOrds) {
        return @($dbOrds | ForEach-Object { Helper-MapSupaOrder $_ })
    }
    return @((Helper-ReadJsonFile "orders.json") | ConvertFrom-Json | ForEach-Object { $_ })
}

function Helper-GetOrderById([string]$oid) {
    if ([string]::IsNullOrWhiteSpace($oid)) { return $null }
    $rows = Helper-SupabaseGet ("orders?select=*&id=eq." + [Uri]::EscapeDataString($oid))
    if ($rows -and @($rows).Count -gt 0) { return (Helper-MapSupaOrder @($rows)[0]) }
    $loc = @((Helper-ReadJsonFile "orders.json") | ConvertFrom-Json | ForEach-Object { $_ })
    return ($loc | Where-Object { $_.id -eq $oid } | Select-Object -First 1)
}

function Helper-LogActivity($section, $actor, $action, $details, $amount, $icon) {
    try {
        $actsJson = Helper-ReadJsonFile "activities.json"
        $acts = $actsJson | ConvertFrom-Json
        if ($null -eq $acts) { $acts = @() }

        $newAct = [PSCustomObject]@{
            id = "act_" + [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() + "_" + [guid]::NewGuid().ToString("N").Substring(0, 8)
            timestamp = [DateTime]::UtcNow.ToString("o")
            section = $section
            actor = $actor
            action = $action
            details = $details
            amount = [int]$amount
            icon = $icon
        }

        $allActs = @($newAct) + @($acts)
        if ($allActs.Count -gt 200) {
            $allActs = $allActs[0..199]
        }
        Helper-WriteJsonFile "activities.json" $allActs

        # Miroir temps réel vers Supabase
        Helper-SupabasePost "activities" @{
            id = $newAct.id
            section = $newAct.section
            actor = $newAct.actor
            action = $newAct.action
            details = $newAct.details
            amount = $newAct.amount
            icon = $newAct.icon
        }
    } catch {
        Write-Output "Error logging activity: $_"
    }
}

# ----------------- PROTECTION DES ROUTES SUPER ADMIN -----------------
# Garder cette liste identique à ADMIN_ROUTES dans api/index.js.
$script:AdminRoutes = @(
    "GET /api/stats", "GET /api/activities", "GET /api/orders",
    "GET /api/disputes", "POST /api/disputes/arbitrate", "GET /api/payouts",
    "GET /api/users", "GET /api/profiles", "GET /api/connections", "GET /api/admin/session",
    "GET /api/voice-demands", "GET /api/voice-analytics", "POST /api/voice-settings",
    "POST /api/lexicon/term", "POST /api/lexicon/variant",
    "GET /api/lexicon/export-csv", "POST /api/lexicon/import-csv"
)

function Helper-SignAdminExpiry([string]$expiry) {
    $hmac = New-Object System.Security.Cryptography.HMACSHA256
    $hmac.Key = [System.Text.Encoding]::UTF8.GetBytes("$($env:ADMIN_TOKEN_SECRET):$($env:ADMIN_PASSWORD)")
    $hash = $hmac.ComputeHash([System.Text.Encoding]::UTF8.GetBytes("difonse_admin.$expiry"))
    return ([BitConverter]::ToString($hash) -replace '-', '').ToLower()
}

function Helper-NewAdminToken {
    $expiry = [string]([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() + 8 * 60 * 60 * 1000)
    return "$expiry." + (Helper-SignAdminExpiry $expiry)
}

function Helper-IsAdminToken([string]$authHeader) {
    if (-not $env:ADMIN_PASSWORD) { return $false }
    if ($authHeader -cnotmatch '^Bearer ([0-9]{13})\.([0-9a-f]{64})$') { return $false }
    $expiry = $Matches[1]
    $signature = $Matches[2]
    if ([long]$expiry -le [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()) { return $false }
    return ($signature -ceq (Helper-SignAdminExpiry $expiry))
}

# Routes qui renvoient toujours une liste JSON, même vide ou à un seul élément.
$script:ListRoutes = @(
    "/api/activities", "/api/products", "/api/orders", "/api/disputes", "/api/payouts",
    "/api/users", "/api/profiles", "/api/connections", "/api/notifications", "/api/voice-demands"
)

# ----------------- ACTIONS ACHETEUR / VENDEUR SUR UNE COMMANDE -----------------
# Garder ces règles identiques à ORDER_ACTIONS dans api/index.js.
$script:OrderActions = @{
    "advance" = @{ party = "seller"; steps = @(2) }
    "confirm" = @{ party = "buyer"; steps = @(3) }
    "return"  = @{ party = "buyer"; steps = @(3) }
    "cancel"  = @{ party = "buyer"; steps = @(2, 3) }
    "dispute" = @{ party = "buyer"; steps = @(2, 3) }
}

function Helper-PhoneKey([string]$phone) {
    $d = $phone -replace '[^0-9]', ''
    if ($d.Length -lt 9) { return "" }
    return $d.Substring($d.Length - 9)
}

# Renvoie $null si l'action est permise, sinon @{ status; error }.
function Helper-CheckOrderAction([string]$action, $order, $body, [bool]$isAdmin) {
    if ($null -eq $order) { return @{ status = 404; error = "Commande introuvable" } }
    if ($isAdmin) { return $null }
    $rule = $script:OrderActions[$action]
    $ownerPhone = if ($rule.party -eq "seller") { $order.vendorPhone } else { $order.clientPhone }
    $key = Helper-PhoneKey ([string]$body.phone)
    if (-not $key -or $key -ne (Helper-PhoneKey ([string]$ownerPhone))) {
        return @{ status = 403; error = "Cette commande n'est pas rattachée à votre compte." }
    }
    if ($rule.steps -notcontains [int]$order.step) {
        return @{ status = 409; error = "Cette action n'est plus possible à l'étape actuelle de la commande." }
    }
    return $null
}

while ($listener.IsListening) {
    try {
        $context = $listener.GetContext()
        $request = $context.Request
        $response = $context.Response

        # CORS
        $response.AddHeader("Access-Control-Allow-Origin", "*")
        $response.AddHeader("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
        $response.AddHeader("Access-Control-Allow-Headers", "Content-Type, Authorization")

        if ($request.HttpMethod -eq "OPTIONS") {
            $response.StatusCode = 200
            $response.Close()
            continue
        }

        $rawPath = [System.Uri]::UnescapeDataString($request.Url.LocalPath)

        # ----------------- REST API ROUTES -----------------
        if ($rawPath.StartsWith("/api/")) {
            $response.ContentType = "application/json; charset=utf-8"
            $respObj = $null

            # Read Body if POST / PUT
            $bodyText = ""
            if ($request.HasEntityBody) {
                $reader = New-Object System.IO.StreamReader($request.InputStream, $request.ContentEncoding)
                $bodyText = $reader.ReadToEnd()
                $reader.Close()
            }
            $bodyObj = $null
            if (-not [string]::IsNullOrWhiteSpace($bodyText)) {
                try { $bodyObj = $bodyText | ConvertFrom-Json } catch { $bodyObj = $null }
            }

            $isAdmin = Helper-IsAdminToken ([string]$request.Headers["Authorization"])
            if (-not $isAdmin -and $script:AdminRoutes -contains "$($request.HttpMethod) $rawPath") {
                $response.StatusCode = 401
                $respObj = @{ success = $false; error = "Accès réservé au Super Admin. Veuillez vous reconnecter." }
            }
            # GET /api/admin/session (Vérifie que le jeton est toujours valide)
            elseif ($rawPath -eq "/api/admin/session" -and $request.HttpMethod -eq "GET") {
                $respObj = @{ success = $true }
            }
            # 1. GET /api/stats (Calculé directement depuis Supabase)
            elseif ($rawPath -eq "/api/stats" -and $request.HttpMethod -eq "GET") {
                $orders = Helper-GetOrdersAuthoritative
                $dbActs = Helper-SupabaseGet "activities?select=*&order=created_at.desc&limit=120"
                $acts = if ($null -ne $dbActs) { @($dbActs) } else { @((Helper-ReadJsonFile "activities.json") | ConvertFrom-Json | ForEach-Object { $_ }) }
                $dbProds = Helper-SupabaseGet "products?select=id"
                $prods = if ($null -ne $dbProds) { @($dbProds) } else { @((Helper-ReadJsonFile "products.json") | ConvertFrom-Json | ForEach-Object { $_ }) }
                $disputes = @((Helper-ReadJsonFile "disputes.json") | ConvertFrom-Json | ForEach-Object { $_ })
                $payouts = @((Helper-ReadJsonFile "payouts.json") | ConvertFrom-Json | ForEach-Object { $_ })

                $totRetainer = 0
                $totVendorPayouts = 0
                $totGmv = 0
                $activeCount = 0
                $totPendingRefunds = 0

                foreach ($o in $orders) {
                    if ([int]$o.step -ge 5) { continue }
                    $totGmv += [int]$o.totalPaid
                    $ret = if ($null -ne $o.platformRetainer) { [int]$o.platformRetainer } elseif ($null -ne $o.commission) { [int]$o.commission } else { [int][Math]::Round($o.vendorBankPrice * 0.05) }
                    $totRetainer += $ret
                    $vNet = if ($null -ne $o.vendorNetPrice) { [int]$o.vendorNetPrice } elseif ($null -ne $o.vendorBankPrice) { [int]$o.vendorBankPrice } else { ([int]$o.totalPaid - $ret) }
                    $totVendorPayouts += $vNet
                    if ([int]$o.step -lt 4) {
                        $activeCount++
                    }
                }

                if ($null -ne $disputes) {
                    foreach ($d in $disputes) {
                        if ($d.status -eq "OPEN") {
                            $totPendingRefunds += $d.amount
                        }
                    }
                }

                $buyerActs = ($acts | Where-Object { $_.section -eq "buyer" }).Count
                $sellerActs = ($acts | Where-Object { $_.section -eq "seller" }).Count
                $platformActs = ($acts | Where-Object { $_.section -eq "platform" -or $_.section -eq "orders" }).Count

                $openDisputesCount = if ($disputes) { ($disputes | Where-Object { $_.status -eq "OPEN" }).Count } else { 0 }

                $respObj = @{
                    totalCommissions = $totRetainer
                    totalRetainers = $totRetainer
                    totalVendorPayouts = $totVendorPayouts
                    totalGMV = $totGmv
                    activeOrders = $activeCount
                    activeEscrowOrders = $activeCount
                    pendingRefundsAmount = $totPendingRefunds
                    openDisputesCount = $openDisputesCount
                    totalProducts = if ($prods) { $prods.Count } else { 0 }
                    totalActivities = if ($acts) { $acts.Count } else { 0 }
                    totalPayouts = if ($payouts) { $payouts.Count } else { 0 }
                    activityCounts = @{
                        buyer = $buyerActs
                        seller = $sellerActs
                        platform = $platformActs
                        total = if ($acts) { $acts.Count } else { 0 }
                    }
                }
            }
            # 2. GET /api/activities (Direct depuis Supabase, plus récentes en premier)
            elseif ($rawPath -eq "/api/activities" -and $request.HttpMethod -eq "GET") {
                $sec = $request.QueryString["section"]
                $dbActs = Helper-SupabaseGet "activities?select=*&order=created_at.desc&limit=120"
                $all = if ($null -ne $dbActs) {
                    @($dbActs | ForEach-Object { [PSCustomObject]@{ id=$_.id; section=$_.section; actor=$_.actor; action=$_.action; details=$_.details; amount=[int]$_.amount; icon=$_.icon; timestamp=$_.created_at } })
                } else {
                    @((Helper-ReadJsonFile "activities.json") | ConvertFrom-Json | ForEach-Object { $_ })
                }

                if (-not [string]::IsNullOrWhiteSpace($sec) -and $sec -ne "all") {
                    $respObj = @($all | Where-Object { $_.section -eq $sec })
                } else {
                    $respObj = @($all)
                }
            }
            # 3. POST /api/activities
            elseif ($rawPath -eq "/api/activities" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    Helper-LogActivity $bodyObj.section $bodyObj.actor $bodyObj.action $bodyObj.details $bodyObj.amount $bodyObj.icon
                    $respObj = @{ success = $true; message = "Activity logged" }
                }
            }
            # 4. GET /api/products
            elseif ($rawPath -eq "/api/products" -and $request.HttpMethod -eq "GET") {
                $respObj = (Helper-ReadJsonFile "products.json") | ConvertFrom-Json
            }
            # 5. POST /api/products (Vendor adds a product with bank price)
            elseif ($rawPath -eq "/api/products" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $prods = (Helper-ReadJsonFile "products.json") | ConvertFrom-Json
                    if ($null -eq $prods) { $prods = @() }

                    $bPrice = [int]$bodyObj.bankPrice
                    $comm = [Math]::Round($bPrice * 0.05)
                    $pubPrice = $bPrice + $comm
                    $oemCode = if ($bodyObj.oem) { $bodyObj.oem } else { "OEM-" + (Get-Random -Minimum 1000 -Maximum 9999) }
                    $veh = if ($bodyObj.vehicle) { $bodyObj.vehicle } else { "Toyota Hilux Vigo 2.5 D-4D" }
                    $condLabel = if ($bodyObj.conditionLabel) { $bodyObj.conditionLabel } elseif ($bodyObj.condition -eq "neuf") { "Neuf d'Origine OEM" } elseif ($bodyObj.condition -eq "occasion") { "Occasion Testée" } else { "Adaptable Certifié" }
                    $mainImg = if ($bodyObj.image) { [string]$bodyObj.image } else { "" }

                    $gallery = if ($null -ne $bodyObj.gallery -and $bodyObj.gallery.Count -gt 0) {
                        @($bodyObj.gallery)
                    } elseif ($mainImg) {
                        @($mainImg)
                    } else {
                        @()
                    }

                    $desc = if ($bodyObj.description) { $bodyObj.description } else { "Pièce " + $bodyObj.name + " (" + $condLabel + ") certifiée compatible pour " + $veh + ". Contrôlée et testée sur banc d'essai à Dakar avant mise en stock avec garantie conformité Difonsé de 2 jours." }

                    $specs = if ($null -ne $bodyObj.specs) {
                        $bodyObj.specs
                    } else {
                        [PSCustomObject]@{
                            oem = $oemCode
                            brand = if ($bodyObj.brand) { $bodyObj.brand } else { "OEM Constructeur" }
                            vehicle = $veh
                            engine = if ($bodyObj.engine) { $bodyObj.engine } else { "2.5 D-4D / 3.0 D-4D Diesel" }
                            years = if ($bodyObj.years) { $bodyObj.years } else { "2005 - 2016" }
                            position = if ($bodyObj.position) { $bodyObj.position } else { "Compartiment Moteur / Châssis" }
                            power = "Standard OEM certifié"
                            testing = "Testé et certifié opérationnel 100% sur banc d'essai"
                            warranty = "Garantie Difonsé 2 jours (48h pour montage mécanicien)"
                        }
                    }

                    $vCode = if ($bodyObj.vendorCode) { $bodyObj.vendorCode } elseif ($bodyObj.vendor_code) { $bodyObj.vendor_code } else { "VND-" + (Get-Random -Minimum 100000 -Maximum 999999) }
                    $vPhone = if ($bodyObj.vendorPhone) { $bodyObj.vendorPhone } elseif ($bodyObj.vendor_phone) { $bodyObj.vendor_phone } else { "" }
                    $prodId = if ($bodyObj.id) { [string]$bodyObj.id } else { "p_" + [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
                    $prodCreatedAt = if ($bodyObj.createdAt) { [string]$bodyObj.createdAt } else { [DateTime]::UtcNow.ToString("o") }

                    $pNameVal = if ($bodyObj.name) { $bodyObj.name } elseif ($bodyObj.title) { $bodyObj.title } else { "Pièce Auto" }
                    $resolvedTermId = if ($bodyObj.partTermId) { $bodyObj.partTermId } elseif ($bodyObj.part_term_id) { $bodyObj.part_term_id } else { $null }
                    $resolvedTermCode = if ($bodyObj.partTermCode) { $bodyObj.partTermCode } elseif ($bodyObj.part_term_code) { $bodyObj.part_term_code } else { $null }
                    if ((-not $resolvedTermId -or -not $resolvedTermCode) -and $pNameVal) {
                        try {
                            $lexDs = Voice-LoadDataset
                            $lexExt = Voice-ExtractCriteria $pNameVal $lexDs.partTerms @() 0.80 0.68
                            if ($lexExt -and $lexExt.part) {
                                if (-not $resolvedTermId) { $resolvedTermId = $lexExt.part.id }
                                if (-not $resolvedTermCode) { $resolvedTermCode = $lexExt.part.code }
                            }
                        } catch {}
                    }

                    $newP = [PSCustomObject]@{
                        id = $prodId
                        name = $pNameVal
                        oem = $oemCode
                        vehicle = $veh
                        category = $bodyObj.category
                        condition = $bodyObj.condition
                        conditionLabel = $condLabel
                        bankPrice = $bPrice
                        commission = $comm
                        publicPrice = $pubPrice
                        vendorId = if ($bodyObj.vendorId) { $bodyObj.vendorId } else { "usr_seller_1" }
                        vendor = if ($bodyObj.vendor) { $bodyObj.vendor } else { "Boutique Modou Pikine" }
                        vendorCode = $vCode
                        vendorPhone = $vPhone
                        hub = if ($bodyObj.hub) { $bodyObj.hub } else { "Pikine" }
                        image = $mainImg
                        gallery = $gallery
                        description = $desc
                        specs = $specs
                        stock = if ($bodyObj.stock) { [int]$bodyObj.stock } else { 1 }
                        compatibleCar = if ($bodyObj.compatibleCar) { $bodyObj.compatibleCar } else { $veh }
                        partTermId = $resolvedTermId
                        partTermCode = $resolvedTermCode
                        createdAt = $prodCreatedAt
                    }

                    $filteredProds = @($prods | Where-Object { $_.id -ne $newP.id })
                    $allProds = @($newP) + $filteredProds
                    Helper-WriteJsonFile "products.json" $allProds

                    Helper-LogActivity "seller" $newP.vendor "ADD_PRODUCT" ("Mise en vente: " + $newP.name + " (Prix banque: " + $newP.bankPrice + " FCFA | Prix client: " + $newP.publicPrice + " FCFA)") $newP.bankPrice "add_circle"

                    # Synchronisation instantanée Supabase (upsert sur id pour zéro doublon)
                    Helper-SupabasePost "products?on_conflict=id" @{
                        id = $newP.id
                        name = $newP.name
                        oem = $newP.oem
                        vehicle = $newP.vehicle
                        category = $newP.category
                        condition = $newP.condition
                        condition_label = $newP.conditionLabel
                        bank_price = $newP.bankPrice
                        commission = $newP.commission
                        public_price = $newP.publicPrice
                        vendor = $newP.vendor
                        vendor_id = $newP.vendorId
                        vendor_code = $newP.vendorCode
                        vendor_phone = $newP.vendorPhone
                        hub = $newP.hub
                        stock = $newP.stock
                        image = $newP.image
                        compatible_car = $newP.compatibleCar
                        part_term_id = $newP.partTermId
                        part_term_code = $newP.partTermCode
                        created_at = $newP.createdAt
                    }

                    # §5.3 : Variantes suggérées par le vendeur (« Autres noms utilisés par vos clients »)
                    if ($newP.partTermId -and $bodyObj.suggestedVariants) {
                        $rawAliases = if ($bodyObj.suggestedVariants -is [System.Array]) { $bodyObj.suggestedVariants } else { ([string]$bodyObj.suggestedVariants) -split '[,;|]' }
                        foreach ($al in $rawAliases) {
                            $alClean = ([string]$al).Trim()
                            if ($alClean.Length -ge 2) {
                                $alNorm = Voice-NormalizeText $alClean
                                if ($alNorm) {
                                    Helper-SupabasePost "part_term_variants" @{
                                        part_term_id = $newP.partTermId
                                        text = $alClean
                                        normalized = $alNorm
                                        source = "VENDEUR"
                                        language = "FR"
                                        status = "A_VALIDER"
                                        hits = 0
                                    }
                                    Helper-LogActivity "seller" $newP.vendor "LEXICON_VARIANT_SUGGESTED" ("Variante vendeur proposée : « " + $alClean + " »") 0 "record_voice_over"
                                }
                            }
                        }
                    }

                    $respObj = @{ success = $true; product = $newP }
                }
            }
            # 5-B. POST /api/products/update
            elseif ($rawPath -eq "/api/products/update" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj -and $bodyObj.id) {
                    $prods = @((Helper-ReadJsonFile "products.json") | ConvertFrom-Json | ForEach-Object { $_ })
                    $found = $prods | Where-Object { $_.id -eq $bodyObj.id } | Select-Object -First 1
                    $bPrice = if ($null -ne $bodyObj.bankPrice) { [int]$bodyObj.bankPrice } elseif ($found) { [int]$found.bankPrice } else { 0 }
                    $comm = [int][Math]::Round($bPrice * 0.05)
                    $pubPrice = $bPrice + $comm
                    $condVal = if ($bodyObj.condition) { [string]$bodyObj.condition } elseif ($found) { [string]$found.condition } else { "occasion" }
                    $condLbl = if ($condVal -eq "neuf") { "Neuf d'Origine OEM" } elseif ($condVal -eq "occasion") { "Occasion Testée" } else { "Adaptable Certifié" }

                    if ($found) {
                        if ($bodyObj.name) { Helper-SetProp $found "name" $bodyObj.name }
                        if ($null -ne $bodyObj.oem) {
                            Helper-SetProp $found "oem" $bodyObj.oem
                            if ($found.specs) { Helper-SetProp $found.specs "oem" $bodyObj.oem }
                        }
                        if ($bodyObj.vehicle) {
                            Helper-SetProp $found "vehicle" $bodyObj.vehicle
                            Helper-SetProp $found "compatibleCar" $bodyObj.vehicle
                            if ($found.specs) { Helper-SetProp $found.specs "vehicle" $bodyObj.vehicle }
                        }
                        if ($bodyObj.category) { Helper-SetProp $found "category" $bodyObj.category }
                        Helper-SetProp $found "condition" $condVal
                        Helper-SetProp $found "conditionLabel" $condLbl
                        Helper-SetProp $found "bankPrice" $bPrice
                        Helper-SetProp $found "commission" $comm
                        Helper-SetProp $found "publicPrice" $pubPrice
                        if ($null -ne $bodyObj.stock) { Helper-SetProp $found "stock" ([int]$bodyObj.stock) }
                        if ($null -ne $bodyObj.image) { Helper-SetProp $found "image" ([string]$bodyObj.image) }
                        if ($bodyObj.description) { Helper-SetProp $found "description" $bodyObj.description }

                        Helper-WriteJsonFile "products.json" $prods
                        Helper-LogActivity "seller" $found.vendor "UPDATE_PRODUCT" ("Modification pièce: " + $found.name + " (Prix net: " + $found.bankPrice + " FCFA, Stock: " + $found.stock + ")") $found.bankPrice "edit"
                    }

                    # Synchronisation directe de la modification dans Supabase
                    $supaPatch = @{
                        bank_price = $bPrice
                        commission = $comm
                        public_price = $pubPrice
                        condition = $condVal
                        condition_label = $condLbl
                    }
                    if ($bodyObj.name) { $supaPatch["name"] = $bodyObj.name }
                    if ($null -ne $bodyObj.oem) { $supaPatch["oem"] = $bodyObj.oem }
                    if ($bodyObj.vehicle) { $supaPatch["vehicle"] = $bodyObj.vehicle; $supaPatch["compatible_car"] = $bodyObj.vehicle }
                    if ($bodyObj.category) { $supaPatch["category"] = $bodyObj.category }
                    if ($null -ne $bodyObj.stock) { $supaPatch["stock"] = [int]$bodyObj.stock }
                    Helper-SupabasePatch ("products?id=eq." + [Uri]::EscapeDataString([string]$bodyObj.id)) $supaPatch

                    $respObj = @{ success = $true; product = $(if ($found) { $found } else { $bodyObj }) }
                }
            }
            # 5-C. POST /api/products/delete
            elseif ($rawPath -eq "/api/products/delete" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj -and $bodyObj.id) {
                    $prods = @((Helper-ReadJsonFile "products.json") | ConvertFrom-Json | ForEach-Object { $_ })
                    $found = $prods | Where-Object { $_.id -eq $bodyObj.id } | Select-Object -First 1
                    if ($found) {
                        $newProds = @($prods | Where-Object { $_.id -ne $bodyObj.id })
                        Helper-WriteJsonFile "products.json" $newProds
                        Helper-LogActivity "seller" $found.vendor "DELETE_PRODUCT" ("Pièce retirée du catalogue: " + $found.name) 0 "delete"
                    }
                    # Suppression directe dans Supabase
                    Helper-SupabaseDelete ("products?id=eq." + [Uri]::EscapeDataString([string]$bodyObj.id))
                    $respObj = @{ success = $true; id = $bodyObj.id }
                }
            }
            # 6. GET /api/orders (Direct depuis Supabase, triées du plus récent au plus ancien)
            elseif ($rawPath -eq "/api/orders" -and $request.HttpMethod -eq "GET") {
                $respObj = Helper-GetOrdersAuthoritative
            }
            # 7. POST /api/orders (Paiement Direct Vendeur & Retainer Plateforme - Unitaire ou Panier Multi-pièces)
            elseif ($rawPath -eq "/api/orders" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $orders = (Helper-ReadJsonFile "orders.json") | ConvertFrom-Json
                    if ($null -eq $orders) { $orders = @() }
                    $users = (Helper-ReadJsonFile "users.json") | ConvertFrom-Json
                    if ($null -eq $users) { $users = @() }

                    $itemsToProcess = @()
                    if ($null -ne $bodyObj.items) {
                        $itemsToProcess = @($bodyObj.items)
                    } else {
                        $itemsToProcess = @($bodyObj)
                    }

                    $createdOrders = @()

                    foreach ($item in $itemsToProcess) {
                        $cmdId = if ($item.id) { [string]$item.id } elseif ($bodyObj.id -and $itemsToProcess.Count -eq 1) { [string]$bodyObj.id } else { "CMD-" + (Get-Random -Minimum 1000 -Maximum 9999) }
                        $pkCode = if ($item.pickupCode) { [string]$item.pickupCode } elseif ($bodyObj.pickupCode -and $itemsToProcess.Count -eq 1) { [string]$bodyObj.pickupCode } else { "PK-" + (Get-Random -Minimum 100 -Maximum 999) }
                        $ordCreatedAt = if ($item.createdAt) { [string]$item.createdAt } elseif ($bodyObj.createdAt) { [string]$bodyObj.createdAt } else { [DateTime]::UtcNow.ToString("o") }

                        $cFirst = if ($item.clientFirstName) { $item.clientFirstName } elseif ($bodyObj.clientFirstName) { $bodyObj.clientFirstName } else { "Acheteur" }
                        $cLast = if ($item.clientLastName) { $item.clientLastName } elseif ($bodyObj.clientLastName) { $bodyObj.clientLastName } else { "Difonsé" }
                        $cFull = if ($item.clientName) { $item.clientName } elseif ($bodyObj.clientName) { $bodyObj.clientName } else { "$cFirst $cLast".Trim() }
                        $cPhone = if ($item.clientPhone) { $item.clientPhone } elseif ($bodyObj.clientPhone) { $bodyObj.clientPhone } else { "" }
                        $cScore = if ($item.solvencyScore) { [int]$item.solvencyScore } elseif ($bodyObj.solvencyScore) { [int]$bodyObj.solvencyScore } else { 98 }
                        $cStatus = if ($item.solvencyStatus) { $item.solvencyStatus } elseif ($bodyObj.solvencyStatus) { $bodyObj.solvencyStatus } else { "Solvable Vérifié" }

                        $vBank = if ($null -ne $item.vendorNetPrice) { [int]$item.vendorNetPrice } elseif ($null -ne $item.vendorBankPrice) { [int]$item.vendorBankPrice } elseif ($null -ne $item.bankPrice) { [int]$item.bankPrice } else { 0 }
                        $retainer = if ($null -ne $item.platformRetainer) { [int]$item.platformRetainer } elseif ($null -ne $item.commission) { [int]$item.commission } else { [int][Math]::Round($vBank * 0.05) }
                        $total = if ($null -ne $item.totalPaid) { [int]$item.totalPaid } else { ($vBank + $retainer) }
                        $prov = if ($item.provider) { $item.provider } elseif ($bodyObj.provider) { $bodyObj.provider } else { "Wave" }

                        $vId = if ($item.vendorId) { $item.vendorId } else { "usr_seller_1" }
                        $vName = if ($item.vendorName) { $item.vendorName } elseif ($item.vendor) { $item.vendor } else { "Boutique Vendeur" }
                        $vCode = if ($item.vendorCode) { $item.vendorCode } elseif ($bodyObj.vendorCode) { $bodyObj.vendorCode } else { "" }
                        $vPhone = if ($item.vendorPhone) { $item.vendorPhone } elseif ($bodyObj.vendorPhone) { $bodyObj.vendorPhone } else { "" }
                        $vHub = if ($item.vendorShopLocation) { $item.vendorShopLocation } elseif ($item.hub) { $item.hub } else { "Dakar" }
                        $pName = if ($item.partName) { $item.partName } elseif ($item.name) { $item.name } else { "Pièce" }
                        $prodId = if ($item.productId) { $item.productId } elseif ($item.id) { $item.id } else { "p1" }

                        $dAddress = if ($item.deliveryAddress) { $item.deliveryAddress } elseif ($bodyObj.deliveryAddress) { $bodyObj.deliveryAddress } else { $cFull }
                        $dNotes = if ($item.deliveryNotes) { $item.deliveryNotes } elseif ($bodyObj.deliveryNotes) { $bodyObj.deliveryNotes } else { "" }
                        $dGps = if ($item.deliveryGps) { $item.deliveryGps } elseif ($bodyObj.deliveryGps) { $bodyObj.deliveryGps } else { $null }
                        $dOrg = if ($bodyObj.garageName) { $bodyObj.garageName } else { "Garage Client Difonsé" }

                        $newO = [PSCustomObject]@{
                            id = $cmdId
                            productId = $prodId
                            partName = $pName
                            clientFirstName = $cFirst
                            clientLastName = $cLast
                            clientName = $cFull
                            clientPhone = $cPhone
                            deliveryAddress = $dAddress
                            deliveryNotes = $dNotes
                            deliveryGps = $dGps
                            solvencyScore = $cScore
                            solvencyStatus = $cStatus
                            vendorId = $vId
                            vendorName = $vName
                            vendorCode = $vCode
                            vendorPhone = $vPhone
                            vendorShopLocation = $vHub
                            vendorBankPrice = $vBank
                            vendorNetPrice = $vBank
                            commission = $retainer
                            platformRetainer = $retainer
                            totalPaid = $total
                            provider = $prov
                            pickupCode = $pkCode
                            step = 2
                            stepLabel = "Payé par Difonsé · Tiak-Tiak en route vers le vendeur"
                            vendorPaymentStatus = "PAID_DIRECT"
                            actionRequired = "Vendeur : Remettre la pièce payée au coursier contre le code $pkCode"
                            timeline = "Acheteur débité via $prov. Retainer Difonsé prélevé ($retainer FCFA). Vendeur payé directement ($vBank FCFA). Livraison : $dAddress"
                            createdAt = $ordCreatedAt
                        }

                        $orders = @($newO) + @($orders | Where-Object { $_.id -ne $newO.id })
                        $createdOrders += @($newO)

                        # Update seller available balance directly
                        foreach ($u in $users) {
                            if ($u.id -eq $vId -or ($vCode -and $u.vendorCode -eq $vCode) -or ($u.shopName -and $u.shopName -eq $vName)) {
                                if ($null -eq $u.PSObject.Properties['availableBalance']) { $u | Add-Member -MemberType NoteProperty -Name 'availableBalance' -Value 0 }
                                if ($null -eq $u.PSObject.Properties['totalSales']) { $u | Add-Member -MemberType NoteProperty -Name 'totalSales' -Value 0 }
                                if ($null -eq $u.PSObject.Properties['totalRetainerPaid']) { $u | Add-Member -MemberType NoteProperty -Name 'totalRetainerPaid' -Value 0 }
                                $u.availableBalance = [int]$u.availableBalance + $vBank
                                $u.totalSales = [int]$u.totalSales + $vBank
                                $u.totalRetainerPaid = [int]$u.totalRetainerPaid + $retainer
                            }
                        }

                        Helper-LogActivity "buyer" $cFull "ORDER_PLACED" ("Commande payée via " + $prov + " : " + $pName + " (" + $total + " FCFA)") $total "shopping_bag"
                        Helper-LogActivity "platform" "Plateforme Difonsé" "RETAINER_COLLECTED" ("Retainer plateforme prélevé : " + $retainer + " FCFA sur commande " + $cmdId) $retainer "savings"
                        Helper-LogActivity "seller" $vName "DIRECT_PAYMENT_RECEIVED" ("Paiement direct reçu : " + $vBank + " FCFA pour " + $pName) $vBank "payments"

                        $cEmail = if ($item.clientEmail) { [string]$item.clientEmail } elseif ($bodyObj.clientEmail) { [string]$bodyObj.clientEmail } else { "" }
                        $cChannel = if ($item.notificationChannel) { [string]$item.notificationChannel } elseif ($bodyObj.notificationChannel) { [string]$bodyObj.notificationChannel } else { "sms" }
                        Helper-SupabasePost "orders?on_conflict=id" @{
                            client_email = $(if ($cEmail) { $cEmail } else { $null })
                            notification_channel = $cChannel
                            id = $newO.id
                            product_id = $newO.productId
                            part_name = $newO.partName
                            client_first_name = $newO.clientFirstName
                            client_last_name = $newO.clientLastName
                            client_name = $newO.clientName
                            client_phone = $newO.clientPhone
                            delivery_address = $newO.deliveryAddress
                            delivery_notes = $newO.deliveryNotes
                            delivery_gps = $newO.deliveryGps
                            solvency_score = $newO.solvencyScore
                            solvency_status = $newO.solvencyStatus
                            vendor_id = $newO.vendorId
                            vendor_code = $newO.vendorCode
                            vendor_name = $newO.vendorName
                            vendor_shop_location = $newO.vendorShopLocation
                            vendor_phone = $newO.vendorPhone
                            payment_provider = $newO.provider
                            vendor_bank_price = $newO.vendorBankPrice
                            vendor_net_price = $newO.vendorNetPrice
                            commission = $newO.commission
                            platform_retainer = $newO.platformRetainer
                            total_paid = $newO.totalPaid
                            pickup_code = $newO.pickupCode
                            step = $newO.step
                            step_label = $newO.stepLabel
                            vendor_payment_status = $newO.vendorPaymentStatus
                            action_required = $newO.actionRequired
                            timeline = $newO.timeline
                            created_at = $newO.createdAt
                        }

                        # Enregistrement et synchronisation automatique du profil acheteur dans Supabase
                        Helper-SyncUserProfileToSupabase @{
                            phone = $newO.clientPhone
                            firstName = $newO.clientFirstName
                            lastName = $newO.clientLastName
                            name = $newO.clientName
                            role = "buyer"
                            organization = $dOrg
                            hub = "Dakar"
                            address = $newO.deliveryAddress
                            deliveryGps = $newO.deliveryGps
                            solvencyScore = $newO.solvencyScore
                            solvencyStatus = $newO.solvencyStatus
                        }

                        # Actualisation immédiate du stock produit en base après vente
                        $soldQty = if ($item.qty) { [Math]::Max(1, [int]$item.qty) } elseif ($item.quantity) { [Math]::Max(1, [int]$item.quantity) } else { 1 }
                        if ($newO.productId) {
                            try {
                                $pRows = Helper-SupabaseGet ("products?select=id,stock&id=eq." + [Uri]::EscapeDataString([string]$newO.productId))
                                if ($pRows -and @($pRows).Count -gt 0) {
                                    $pRow = @($pRows)[0]
                                    $curDbStock = if ($null -ne $pRow.stock) { [int]$pRow.stock } else { 1 }
                                    $nextDbStock = $curDbStock - $soldQty
                                    if ($nextDbStock -le 0) {
                                        Helper-SupabaseDelete ("products?id=eq." + [Uri]::EscapeDataString([string]$newO.productId))
                                    } else {
                                        Helper-SupabasePatch ("products?id=eq." + [Uri]::EscapeDataString([string]$newO.productId)) @{ stock = $nextDbStock }
                                    }
                                }
                                $localProds = @((Helper-ReadJsonFile "products.json") | ConvertFrom-Json | ForEach-Object { $_ })
                                $updatedLocalProds = @()
                                foreach ($lp in $localProds) {
                                    if ($lp.id -eq $newO.productId) {
                                        $curS = if ($null -ne $lp.stock) { [int]$lp.stock } else { 1 }
                                        $nxtS = $curS - $soldQty
                                        if ($nxtS -gt 0) {
                                            $lp.stock = $nxtS
                                            $updatedLocalProds += @($lp)
                                        }
                                    } else {
                                        $updatedLocalProds += @($lp)
                                    }
                                }
                                Helper-WriteJsonFile "products.json" $updatedLocalProds
                            } catch {}
                        }

                        Helper-NotifyBothParties $newO "ORDER_PLACED" "" "buyer" $cEmail
                    }

                    Helper-WriteJsonFile "orders.json" $orders
                    Helper-WriteJsonFile "users.json" $users

                    $respObj = @{
                        success = $true
                        count = $createdOrders.Count
                        order = $createdOrders[0]
                        orders = $createdOrders
                    }
                }
            }
            # 8. POST /api/orders/advance (Persiste dans Supabase + notifications bilatérales)
            elseif ($rawPath -eq "/api/orders/advance" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $oid = if ($bodyObj.id) { [string]$bodyObj.id } else { [string]$bodyObj.orderId }
                    $found = Helper-GetOrderById $oid
                    $denied = Helper-CheckOrderAction "advance" $found $bodyObj $isAdmin
                    if ($null -eq $denied) {
                        $found.step = 3
                        $found.stepLabel = "Pièce livrée au Garage · Montage & Essai en cours (48h)"
                        $found.actionRequired = "Mécanicien : Tester la pièce sur le véhicule et valider conformité"
                        $found.timeline = "Remise effectuée au coursier avec code " + $found.pickupCode + ". Délai d'essai 48h démarré."

                        Helper-SupabasePatch ("orders?id=eq." + [Uri]::EscapeDataString($found.id)) @{
                            step = 3; step_label = $found.stepLabel; action_required = $found.actionRequired; timeline = $found.timeline
                        }
                        Helper-LogActivity "seller" $found.vendorName "COURIER_PICKUP" ("Pièce remise au coursier pour " + $found.id + " contre code " + $found.pickupCode) 0 "local_shipping"
                        Helper-LogActivity "platform" "Plateforme Difonsé" "TEST_PERIOD_STARTED" ("Délai d'essai 48h démarré pour " + $found.id) 0 "timer"
                        Helper-NotifyBothParties $found "ORDER_ADVANCE"
                    }
                    if ($null -ne $denied) {
                        $response.StatusCode = $denied.status
                        $respObj = @{ success = $false; error = $denied.error }
                    }
                    else { $respObj = @{ success = $true; order = $found } }
                }
            }
            # 9. POST /api/orders/confirm (Persiste dans Supabase + notifications bilatérales)
            elseif ($rawPath -eq "/api/orders/confirm" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $oid = if ($bodyObj.id) { [string]$bodyObj.id } else { [string]$bodyObj.orderId }
                    $found = Helper-GetOrderById $oid
                    $denied = Helper-CheckOrderAction "confirm" $found $bodyObj $isAdmin
                    if ($null -eq $denied) {
                        $found.step = 4
                        $found.stepLabel = "Pièce Conforme Validée · Transaction Clôturée"
                        $found.actionRequired = "Aucune action requise (Terminé)"
                        $found.timeline = "Validé conforme par le mécanicien / superviseur. Transaction finalisée avec succès."

                        Helper-SupabasePatch ("orders?id=eq." + [Uri]::EscapeDataString($found.id)) @{
                            step = 4; step_label = $found.stepLabel; action_required = $found.actionRequired; timeline = $found.timeline
                        }
                        Helper-LogActivity "buyer" $found.clientName "CONFORMITY_CONFIRMED" ("Montage validé conforme pour " + $found.id) 0 "verified"
                        Helper-LogActivity "platform" "Plateforme Difonsé" "TRANSACTION_FINALIZED" ("Transaction " + $found.id + " clôturée : Vendeur " + $found.vendorName + " rémunéré directement") 0 "task_alt"
                        Helper-NotifyBothParties $found "ORDER_CONFIRMED"
                    }
                    if ($null -ne $denied) {
                        $response.StatusCode = $denied.status
                        $respObj = @{ success = $false; error = $denied.error }
                    }
                    else { $respObj = @{ success = $true; order = $found } }
                }
            }
            # 9b. POST /api/orders/return (Persiste dans Supabase + notifications bilatérales)
            elseif ($rawPath -eq "/api/orders/return" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $oid = if ($bodyObj.id) { [string]$bodyObj.id } else { [string]$bodyObj.orderId }
                    $found = Helper-GetOrderById $oid
                    $denied = Helper-CheckOrderAction "return" $found $bodyObj $isAdmin
                    if ($null -eq $denied) {
                        $reasonText = if ($bodyObj.reason) { [string]$bodyObj.reason } else { "Pièce non conforme retournée" }
                        $found.step = 5
                        $found.vendorPaymentStatus = "RETURNED_REFUNDED"
                        $found.stepLabel = "Pièce Non Conforme Retournée · Remboursement Effectué (Garantie 2 Jours)"
                        $found.actionRequired = "Coursier Tiak-Tiak : Restituer la pièce au vendeur · Acheteur remboursé via Wave/OM"
                        $found.timeline = "Garantie conformité 2 jours invoquée : $reasonText. Remboursement intégral de $($found.totalPaid) FCFA exécuté."

                        Helper-SupabasePatch ("orders?id=eq." + [Uri]::EscapeDataString($found.id)) @{
                            step = 5; step_label = $found.stepLabel; action_required = $found.actionRequired; timeline = $found.timeline; vendor_payment_status = "RETURNED_REFUNDED"
                        }
                        Helper-LogActivity "buyer" $found.clientName "PART_RETURN_REQUESTED" ("Retour pièce non conforme sous garantie 2 jours pour " + $found.id) $found.totalPaid "replay"
                        Helper-LogActivity "platform" "Plateforme Difonsé" "BUYER_REFUNDED" ("Remboursement intégral effectué : " + $found.totalPaid + " FCFA à " + $found.clientName) $found.totalPaid "payments"
                        Helper-NotifyBothParties $found "ORDER_RETURNED" $reasonText
                    }
                    if ($null -ne $denied) {
                        $response.StatusCode = $denied.status
                        $respObj = @{ success = $false; error = $denied.error }
                    }
                    else { $respObj = @{ success = $true; order = $found } }
                }
            }
            # 9c. POST /api/orders/cancel (Annulation par l'acheteur OU Super Admin + Supabase + notifications bilatérales)
            elseif ($rawPath -eq "/api/orders/cancel" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $oid = if ($bodyObj.id) { [string]$bodyObj.id } else { [string]$bodyObj.orderId }
                    $cancelledBy = if (-not $isAdmin) { "buyer" } elseif ($bodyObj.cancelledBy) { ([string]$bodyObj.cancelledBy).ToLower() } else { "admin" }
                    $found = Helper-GetOrderById $oid
                    $denied = Helper-CheckOrderAction "cancel" $found $bodyObj $isAdmin
                    if ($null -eq $denied) {
                        $reasonText = if ($bodyObj.reason) { [string]$bodyObj.reason } elseif ($cancelledBy -eq "buyer") { "Annulation demandée par l'acheteur" } else { "Annulation par le Superviseur Difonsé" }
                        $found.step = 5
                        $found.vendorPaymentStatus = if ($cancelledBy -eq "buyer") { "CANCELLED_BY_BUYER" } else { "CANCELLED_REFUNDED" }
                        $found.stepLabel = if ($cancelledBy -eq "buyer") { "Commande Annulée par l'Acheteur · Remboursement Déclenché" } else { "Commande Annulée par le Super Admin · Acheteur Remboursé" }
                        $found.actionRequired = "Commande annulée. Remboursement intégral acheteur via " + $found.provider
                        $found.timeline = "$($found.stepLabel) : $reasonText. Remboursement de $($found.totalPaid) FCFA exécuté."

                        Helper-SupabasePatch ("orders?id=eq." + [Uri]::EscapeDataString($found.id)) @{
                            step = 5; step_label = $found.stepLabel; action_required = $found.actionRequired; timeline = $found.timeline; vendor_payment_status = $found.vendorPaymentStatus
                        }
                        $actSec = if ($cancelledBy -eq "buyer") { "buyer" } else { "platform" }
                        $actWho = if ($cancelledBy -eq "buyer") { $found.clientName } else { "Super Admin" }
                        $actCode = if ($cancelledBy -eq "buyer") { "ORDER_CANCELLED_BY_BUYER" } else { "ORDER_CANCELLED" }
                        Helper-LogActivity $actSec $actWho $actCode ("Commande " + $found.id + " annulée (" + $reasonText + "). Remboursement de " + $found.totalPaid + " FCFA déclenché.") $found.totalPaid "cancel"
                        Helper-NotifyBothParties $found "ORDER_CANCELLED" $reasonText $cancelledBy
                    }
                    if ($null -ne $denied) {
                        $response.StatusCode = $denied.status
                        $respObj = @{ success = $false; error = $denied.error }
                    }
                    else { $respObj = @{ success = $true; order = $found } }
                }
            }
            # 10. POST /api/orders/dispute (Buyer raises dispute on an order)
            elseif ($rawPath -eq "/api/orders/dispute" -and $request.HttpMethod -eq "POST") {
                $foundOrder = if ($null -ne $bodyObj) { Helper-GetOrderById ([string]$bodyObj.orderId) } else { $null }
                $denied = Helper-CheckOrderAction "dispute" $foundOrder $bodyObj $isAdmin
                if ($null -ne $denied) {
                    $response.StatusCode = $denied.status
                    $respObj = @{ success = $false; error = $denied.error }
                }
                else {
                    $foundOrder.step = 5
                    $foundOrder.stepLabel = "Litige Ouvert · Arbitrage en Cours"
                    $foundOrder.actionRequired = "Superviseur : Arbitrage contradictoire requis"
                    $foundOrder.timeline = "Litige déclaré par le garage : " + $bodyObj.reason
                    Helper-SupabasePatch ("orders?id=eq." + [Uri]::EscapeDataString($foundOrder.id)) @{
                        step = 5; step_label = $foundOrder.stepLabel; action_required = $foundOrder.actionRequired; timeline = $foundOrder.timeline
                    }

                    $disputes = (Helper-ReadJsonFile "disputes.json") | ConvertFrom-Json
                    if ($null -eq $disputes) { $disputes = @() }

                    $newDispId = "DIF-" + [DateTime]::UtcNow.Year + "-" + (Get-Random -Minimum 100000 -Maximum 999999)
                    $newDisp = [PSCustomObject]@{
                        id = $newDispId
                        orderId = $bodyObj.orderId
                        partName = $foundOrder.partName
                        buyerName = $foundOrder.clientName
                        buyerPhone = $foundOrder.clientPhone
                        vendorName = $foundOrder.vendorName
                        vendorPhone = [string]$foundOrder.vendorPhone
                        amount = $foundOrder.totalPaid
                        provider = $foundOrder.provider
                        reason = $bodyObj.reason
                        buyerStatement = $bodyObj.buyerStatement
                        vendorStatement = "En attente de retour de la pièce pour vérification en boutique."
                        status = "OPEN"
                        statusLabel = "Litige Ouvert · Fonds Gelés"
                        actionRequired = "Arbitrage Superviseur requis (Remboursement ou Déblocage)"
                        createdAt = [DateTime]::UtcNow.ToString("o")
                    }

                    $allDisps = @($newDisp) + @($disputes)
                    Helper-WriteJsonFile "disputes.json" $allDisps

                    Helper-LogActivity "buyer" $newDisp.buyerName "DISPUTE_OPENED" ("Litige ouvert " + $newDisp.id + " pour commande " + $newDisp.orderId + " (" + $newDisp.reason + ")") $newDisp.amount "report_problem"
                    Helper-LogActivity "arbitration" "Plateforme Difonsé" "DISPUTE_OPENED" ("Dossier litige ouvert " + $newDisp.id + " (" + $newDisp.amount + " FCFA)") $newDisp.amount "gavel"

                    $respObj = @{ success = $true; dispute = $newDisp }
                }
            }
            # 11. GET /api/disputes
            elseif ($rawPath -eq "/api/disputes" -and $request.HttpMethod -eq "GET") {
                $respObj = (Helper-ReadJsonFile "disputes.json") | ConvertFrom-Json
            }
            # 12. POST /api/disputes/arbitrate (Admin resolves dispute with SHA-256 seal)
            elseif ($rawPath -eq "/api/disputes/arbitrate" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $dId = $bodyObj.dossierId
                    $decision = if ($bodyObj.decision) { $bodyObj.decision } else { "REFUND_BUYER" }
                    $disputes = (Helper-ReadJsonFile "disputes.json") | ConvertFrom-Json
                    $targetDisp = $null

                    foreach ($d in $disputes) {
                        if ($d.id -eq $dId -or $d.orderId -eq $dId) {
                            $d.status = "RESOLVED"
                            $d.statusLabel = if ($decision -eq "REFUND_BUYER") { "Résolu · Remboursement Acheteur Scellé" } else { "Résolu · Fonds Libérés Vendeur" }
                            $d.actionRequired = "Dossier clos (Archivé)"
                            $targetDisp = $d
                        }
                    }
                    Helper-WriteJsonFile "disputes.json" $disputes

                    # SHA-256 seal computation
                    $nowStr = [DateTime]::UtcNow.ToString("o")
                    $amt = if ($targetDisp) { $targetDisp.amount } else { 49500 }
                    $recip = if ($targetDisp) { $targetDisp.buyerName } else { "Acheteur" }
                    $rawSign = "${dId}_${amt}_${recip}_${nowStr}_DIFONSE_ARBITRATION_FINAL"
                    $sha = [System.Security.Cryptography.SHA256]::Create()
                    $hashBytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($rawSign))
                    $sha256Seal = [BitConverter]::ToString($hashBytes).Replace("-","").ToLower()

                    # Update associated order
                    if ($null -ne $targetDisp) {
                        $orders = (Helper-ReadJsonFile "orders.json") | ConvertFrom-Json
                        foreach ($o in $orders) {
                            if ($o.id -eq $targetDisp.orderId) {
                                $o.step = 6
                                $o.stepLabel = "Remboursement Intégral Scellé SHA-256"
                                $o.actionRequired = "Dossier archivé · Empreinte " + $sha256Seal.Substring(0, 12) + "..."
                                $o.timeline = "Litige clos. Remboursement Wave exécuté avec sceau SHA-256."
                            }
                        }
                        Helper-WriteJsonFile "orders.json" $orders
                    }

                    Helper-LogActivity "arbitration" "Comité d'Arbitrage Difonsé" "ARBITRATION_RESOLVED" ("Litige " + $dId + " scellé SHA-256 (" + $sha256Seal.Substring(0, 16) + "...). Remboursement intégral de " + $amt + " FCFA via Wave.") $amt "verified_user"

                    $respObj = @{
                        success = $true
                        dossierId = $dId
                        decision = $decision
                        sha256Seal = $sha256Seal
                        amount = $amt
                        status = "RESOLVED"
                        message = "Litige scellé et exécuté avec succès."
                    }
                }
            }
            # 13. GET /api/payouts
            elseif ($rawPath -eq "/api/payouts" -and $request.HttpMethod -eq "GET") {
                $respObj = (Helper-ReadJsonFile "payouts.json") | ConvertFrom-Json
            }
            # 14. POST /api/payouts (Vendor payout to Wave/OM)
            elseif ($rawPath -eq "/api/payouts" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $payouts = (Helper-ReadJsonFile "payouts.json") | ConvertFrom-Json
                    if ($null -eq $payouts) { $payouts = @() }

                    $amt = [int]$bodyObj.amount
                    $phone = $bodyObj.phone
                    $prov = $bodyObj.provider

                    $users = (Helper-ReadJsonFile "users.json") | ConvertFrom-Json
                    $vUser = $null
                    foreach ($u in $users) {
                        if ($u.role -eq "seller") {
                            $vUser = $u
                            if ($u.availableBalance -ge $amt) {
                                $u.availableBalance -= $amt
                            }
                            break
                        }
                    }
                    Helper-WriteJsonFile "users.json" $users

                    $newPay = [PSCustomObject]@{
                        id = "pay_" + (Get-Random -Minimum 100 -Maximum 999)
                        vendorId = if ($vUser) { $vUser.id } else { "usr_seller_1" }
                        vendorName = if ($vUser) { $vUser.shopName } else { "Boutique Modou" }
                        amount = $amt
                        provider = $prov
                        recipientPhone = $phone
                        status = "COMPLETED"
                        actionRequired = "Aucune (Virement automatique exécuté)"
                        timestamp = [DateTime]::UtcNow.ToString("o")
                    }

                    $allPayouts = @($newPay) + @($payouts)
                    Helper-WriteJsonFile "payouts.json" $allPayouts

                    Helper-LogActivity "seller" $newPay.vendorName "PAYOUT_TRANSFER" ("Virement " + $prov + " effectué avec succès vers " + $phone + " (" + $amt + " FCFA)") $amt "arrow_circle_up"
                    $respObj = @{ success = $true; payout = $newPay; newBalance = if ($vUser) { $vUser.availableBalance } else { 0 } }
                }
            }
            # 15. GET /api/users
            elseif ($rawPath -eq "/api/users" -and $request.HttpMethod -eq "GET") {
                $respObj = (Helper-ReadJsonFile "users.json") | ConvertFrom-Json
            }
            # 16. POST /api/users/upgrade-seller (Buyer clicks "Devenir Vendeur")
            elseif ($rawPath -eq "/api/users/upgrade-seller" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $users = (Helper-ReadJsonFile "users.json") | ConvertFrom-Json
                    if ($null -eq $users) { $users = @() }

                    $newSeller = [PSCustomObject]@{
                        id = "usr_seller_" + [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
                        role = "seller"
                        name = if ($bodyObj.name) { $bodyObj.name } elseif ($bodyObj.title) { $bodyObj.title } else { "Pièce Auto" }
                        shopName = $bodyObj.shopName
                        ninea = if ($bodyObj.ninea) { $bodyObj.ninea } else { "00" + (Get-Random -Minimum 1000000 -Maximum 9999999) + "-2K" }
                        boxNumber = if ($bodyObj.boxNumber) { $bodyObj.boxNumber } else { "Box #" + (Get-Random -Minimum 10 -Maximum 299) }
                        phone = $bodyObj.phone
                        hub = if ($bodyObj.hub) { $bodyObj.hub } else { "Pikine" }
                        availableBalance = 0
                        totalSales = 0
                        rating = 5.0
                        isOpen = $true
                        registeredAt = [DateTime]::UtcNow.ToString("o")
                    }

                    $allUsers = @($newSeller) + @($users)
                    Helper-WriteJsonFile "users.json" $allUsers

                    Helper-LogActivity "seller" $newSeller.shopName "SELLER_REGISTERED" ("Nouvelle boutique créée : " + $newSeller.shopName + " au hub " + $newSeller.hub) 0 "store"
                    $respObj = @{ success = $true; seller = $newSeller }
                }
            }
            # 17. POST /api/auth/login
            elseif ($rawPath -eq "/api/auth/login" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $users = (Helper-ReadJsonFile "users.json") | ConvertFrom-Json
                    if ($null -eq $users) { $users = @() }

                    $cleanPh = if ($bodyObj.phone) { ($bodyObj.phone -replace '[^0-9]', '') } else { '' }
                    $isRegisterMode = ($bodyObj.mode -eq 'register')
                    $matched = $null
                    if (-not $isRegisterMode) {
                        if ($bodyObj.id) {
                            $matched = $users | Where-Object { $_.id -eq $bodyObj.id } | Select-Object -First 1
                        }
                        if (-not $matched -and $bodyObj.vendorCode) {
                            $matched = $users | Where-Object { $_.vendorCode -eq $bodyObj.vendorCode -and $_.role -eq $bodyObj.role } | Select-Object -First 1
                        }
                        if (-not $matched -and $cleanPh) {
                            $phSuffix = $cleanPh.Substring([Math]::Max(0, $cleanPh.Length - 9))
                            $matched = $users | Where-Object { 
                                $uClean = ($_.phone -replace '[^0-9]', '')
                                $uClean.EndsWith($phSuffix) -and $_.role -eq $bodyObj.role
                            } | Select-Object -First 1
                        }
                    }

                    $isDemoModou = (-not $isRegisterMode -and $bodyObj.role -eq 'seller' -and $cleanPh.EndsWith('778904512') -and $bodyObj.firstName -and $bodyObj.firstName.ToLower().Trim() -eq 'modou' -and $bodyObj.lastName -and $bodyObj.lastName.ToLower().Trim() -eq 'ndiaye')
                    $isDemoAmadou = ($bodyObj.role -eq 'buyer' -and $cleanPh.EndsWith('774501234') -and $bodyObj.firstName -and $bodyObj.firstName.ToLower().Trim() -eq 'amadou' -and $bodyObj.lastName -and $bodyObj.lastName.ToLower().Trim() -eq 'diallo')

                    $fn = if ($bodyObj.firstName) { $bodyObj.firstName } elseif ($matched -and $matched.firstName) { $matched.firstName } elseif ($isDemoAmadou) { "Amadou" } elseif ($isDemoModou) { "Modou" } else { "" }
                    $ln = if ($bodyObj.lastName) { $bodyObj.lastName } elseif ($matched -and $matched.lastName) { $matched.lastName } elseif ($isDemoAmadou) { "Diallo" } elseif ($isDemoModou) { "Ndiaye" } else { "" }
                    $ph = if ($bodyObj.phone) { $bodyObj.phone } elseif ($matched -and $matched.phone) { $matched.phone } elseif ($isDemoAmadou) { "+221 77 450 12 34" } elseif ($isDemoModou) { "+221 77 890 45 12" } else { "" }
                    $fullN = if ($fn -or $ln) { "$fn $ln".Trim() } else { if ($isDemoAmadou) { "Amadou Diallo" } elseif ($isDemoModou) { "Modou Ndiaye" } else { "Utilisateur Difonsé" } }

                    $uniqueSuffix = if ($cleanPh) { $cleanPh } else { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
                    $userId = if ($matched) { $matched.id } elseif ($isDemoModou) { "usr_seller_1" } elseif ($isDemoAmadou) { "usr_buyer_1" } elseif ($bodyObj.id) { $bodyObj.id } else { "usr_" + $bodyObj.role + "_" + $uniqueSuffix + "_" + (Get-Random -Minimum 100 -Maximum 999) }
                    $vCode = if ($matched -and $matched.vendorCode) { $matched.vendorCode } elseif ($bodyObj.vendorCode) { $bodyObj.vendorCode } else { "VND-" + (Get-Random -Minimum 100000 -Maximum 999999) }

                    $sessUser = [PSCustomObject]@{
                        id = $userId
                        vendorCode = if ($bodyObj.role -eq 'seller') { $vCode } else { $null }
                        role = $bodyObj.role
                        firstName = $fn
                        lastName = $ln
                        name = $fullN
                        phone = $ph
                        garageName = if ($bodyObj.garageName) { $bodyObj.garageName } elseif ($matched -and $matched.garageName) { $matched.garageName } elseif ($isDemoAmadou) { "Garage Castors Dakar" } else { "" }
                        shopName = if ($bodyObj.shopName) { $bodyObj.shopName } elseif ($matched -and $matched.shopName) { $matched.shopName } elseif ($isDemoModou) { "Boutique Modou Pièces Auto" } else { "" }
                        location = if ($bodyObj.location) { $bodyObj.location } elseif ($bodyObj.hub) { $bodyObj.hub } elseif ($matched -and $matched.location) { $matched.location } else { "Dakar" }
                        hub = if ($bodyObj.location) { $bodyObj.location } elseif ($bodyObj.hub) { $bodyObj.hub } elseif ($matched -and $matched.hub) { $matched.hub } else { "Dakar" }
                        activeCar = if ($matched -and $matched.activeCar) { $matched.activeCar } elseif ($isDemoAmadou) { "Toyota Hilux Vigo 2.5 D-4D" } else { "" }
                        solvencyScore = if ($matched -and $matched.solvencyScore) { $matched.solvencyScore } elseif ($bodyObj.role -eq 'buyer') { 98 } else { 95 }
                        solvencyStatus = if ($matched -and $matched.solvencyStatus) { $matched.solvencyStatus } elseif ($bodyObj.role -eq 'buyer') { "Solvable Vérifié" } else { "Vendeur Certifié" }
                        solvencyDetails = "Client vérifié par Wave / Orange Money sans défaut de paiement."
                        availableBalance = if ($matched -and $null -ne $matched.availableBalance) { $matched.availableBalance } elseif ($isDemoModou) { 570000 } else { 0 }
                        totalSales = if ($matched -and $null -ne $matched.totalSales) { $matched.totalSales } elseif ($isDemoModou) { 2390000 } else { 0 }
                        totalRetainerPaid = if ($matched -and $null -ne $matched.totalRetainerPaid) { $matched.totalRetainerPaid } elseif ($isDemoModou) { 239000 } else { 0 }
                        rating = if ($matched -and $matched.rating) { $matched.rating } else { 5.0 }
                        isOpen = $true
                    }

                    # Persistance locale dans users.json (par id ou vendorCode pour éviter les collisions)
                    $userList = @($users)
                    $existIdx = -1
                    if (-not $isRegisterMode) {
                        for ($i = 0; $i -lt $userList.Count; $i++) {
                            if ($userList[$i].id -eq $sessUser.id -or ($sessUser.vendorCode -and $userList[$i].vendorCode -eq $sessUser.vendorCode)) {
                                $existIdx = $i; break
                            }
                        }
                    }
                    if ($existIdx -ge 0) {
                        $userList[$existIdx] = $sessUser
                    } else {
                        $userList += $sessUser
                    }
                    Helper-WriteJsonFile "users.json" $userList

                    # Synchronisation Supabase en arrière-plan
                    Helper-SyncUserProfileToSupabase $sessUser

                    Helper-LogActivity $sessUser.role $sessUser.name "LOGIN" ("Connexion réussie : " + $sessUser.name + " (" + $sessUser.role + " - Solvabilité: " + $sessUser.solvencyScore + "/100)") 0 "login"
                    $respObj = @{ success = $true; user = $sessUser }
                }
            }
            # 18. GET /api/profiles
            elseif ($rawPath -eq "/api/profiles" -and $request.HttpMethod -eq "GET") {
                $respObj = Helper-SupabaseGet "profiles?select=*&order=created_at.desc"
            }
            # 18-B. GET /api/connections
            elseif ($rawPath -eq "/api/connections" -and $request.HttpMethod -eq "GET") {
                $respObj = Helper-SupabaseGet "user_connections?select=*&order=connected_at.desc&limit=100"
            }
            # 19. POST /api/profiles
            elseif ($rawPath -eq "/api/profiles" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $users = (Helper-ReadJsonFile "users.json") | ConvertFrom-Json
                    if ($null -eq $users) { $users = @() }
                    $userList = @($users)
                    $ph = if ($bodyObj.phone) { $bodyObj.phone } else { "" }
                    $profItem = [PSCustomObject]@{
                        phone = $ph
                        firstName = if ($bodyObj.firstName) { $bodyObj.firstName } else { "Utilisateur" }
                        lastName = if ($bodyObj.lastName) { $bodyObj.lastName } else { "Difonsé" }
                        name = if ($bodyObj.firstName -or $bodyObj.lastName) { ($bodyObj.firstName + " " + $bodyObj.lastName).Trim() } else { "Utilisateur Difonsé" }
                        role = if ($bodyObj.role) { $bodyObj.role } else { "buyer" }
                        shopName = if ($bodyObj.shopName) { $bodyObj.shopName } else { "" }
                        garageName = if ($bodyObj.garageName) { $bodyObj.garageName } else { "" }
                        organization = if ($bodyObj.organization) { $bodyObj.organization } elseif ($bodyObj.shopName) { $bodyObj.shopName } elseif ($bodyObj.garageName) { $bodyObj.garageName } else { "" }
                        hub = if ($bodyObj.hub) { $bodyObj.hub } elseif ($bodyObj.location) { $bodyObj.location } else { "Dakar" }
                        address = if ($bodyObj.address) { $bodyObj.address } else { "" }
                        gps = if ($bodyObj.gps) { $bodyObj.gps } else { $null }
                        solvencyScore = if ($bodyObj.solvencyScore) { [int]$bodyObj.solvencyScore } else { 98 }
                        solvencyStatus = if ($bodyObj.solvencyStatus) { $bodyObj.solvencyStatus } elseif ($bodyObj.role -eq "seller") { "Vendeur Certifié" } else { "Solvable Vérifié" }
                    }
                    $existIdx = -1
                    for ($i = 0; $i -lt $userList.Count; $i++) {
                        if ($userList[$i].phone -eq $ph -and $userList[$i].role -eq $profItem.role) {
                            $existIdx = $i; break
                        }
                    }
                    if ($existIdx -ge 0) {
                        $userList[$existIdx] = $profItem
                    } else {
                        $userList += $profItem
                    }
                    Helper-WriteJsonFile "users.json" $userList
                    $syncItem = $profItem.PSObject.Copy()
                    foreach ($name in "email", "vendorCode", "availableBalance", "totalSales") { Helper-SetProp $syncItem $name $bodyObj.$name }
                    Helper-SyncUserProfileToSupabase $syncItem
                    $respObj = @{ success = $true; profile = $profItem }
                }
            }
            # 20-A. GET /api/notifications (Notifications pour acheteur ou vendeur)
            elseif ($rawPath -eq "/api/notifications" -and $request.HttpMethod -eq "GET") {
                $roleQ = ([string]$request.QueryString["role"]).ToLower()
                $phoneQ = ([string]$request.QueryString["phone"]) -replace '[^0-9]', ''
                if ($phoneQ.Length -gt 9) { $phoneQ = $phoneQ.Substring($phoneQ.Length - 9) }
                $emailQ = ([string]$request.QueryString["email"]).Trim().ToLower()
                $vCodeQ = ([string]$request.QueryString["vendorCode"]).Trim()

                $qStr = "notifications?select=*&order=created_at.desc&limit=100"
                if ($roleQ) { $qStr += "&recipient_role=eq." + [Uri]::EscapeDataString($roleQ) }
                $rows = Helper-SupabaseGet $qStr
                if ($null -eq $rows) { $rows = @() }

                $filtered = @($rows | Where-Object {
                    if ($roleQ -eq "seller") {
                        $nPh = ([string]$_.recipient_phone) -replace '[^0-9]', ''
                        if ($nPh.Length -gt 9) { $nPh = $nPh.Substring($nPh.Length - 9) }
                        if ($vCodeQ -and $_.vendor_code -eq $vCodeQ) { return $true }
                        if ($phoneQ -and $nPh -and $nPh -eq $phoneQ) { return $true }
                        return ($isAdmin -and -not $vCodeQ -and -not $phoneQ)
                    } elseif ($roleQ -eq "buyer") {
                        $nPh = ([string]$_.recipient_phone) -replace '[^0-9]', ''
                        if ($nPh.Length -gt 9) { $nPh = $nPh.Substring($nPh.Length - 9) }
                        $nEm = ([string]$_.recipient_email).Trim().ToLower()
                        if ($phoneQ -and $nPh -and $nPh -eq $phoneQ) { return $true }
                        if ($emailQ -and $nEm -and $nEm -eq $emailQ) { return $true }
                        return ($isAdmin -and -not $phoneQ -and -not $emailQ)
                    }
                    return $isAdmin
                })
                $respObj = $filtered
            }
            # 20-B. POST /api/notifications/read
            elseif ($rawPath -eq "/api/notifications/read" -and $request.HttpMethod -eq "POST") {
                if ($bodyObj -and $bodyObj.id) {
                    Helper-SupabasePatch ("notifications?id=eq." + [Uri]::EscapeDataString([string]$bodyObj.id)) @{ is_read = $true }
                } elseif ($bodyObj -and $bodyObj.ids) {
                    foreach ($nid in @($bodyObj.ids)) {
                        Helper-SupabasePatch ("notifications?id=eq." + [Uri]::EscapeDataString([string]$nid)) @{ is_read = $true }
                    }
                }
                $respObj = @{ success = $true }
            }
            # 20-C. POST /api/notifications
            elseif ($rawPath -eq "/api/notifications" -and $request.HttpMethod -eq "POST") {
                if ($null -ne $bodyObj) {
                    $row = @{
                        order_id = if ($bodyObj.orderId) { [string]$bodyObj.orderId } else { "" }
                        recipient_role = if ($bodyObj.recipientRole) { [string]$bodyObj.recipientRole } else { "buyer" }
                        recipient_name = if ($bodyObj.recipientName) { [string]$bodyObj.recipientName } else { "Client" }
                        recipient_phone = if ($bodyObj.recipientPhone) { [string]$bodyObj.recipientPhone } else { "" }
                        recipient_email = if ($bodyObj.recipientEmail) { [string]$bodyObj.recipientEmail } else { "" }
                        vendor_code = if ($bodyObj.vendorCode) { [string]$bodyObj.vendorCode } else { $null }
                        channel = if ($bodyObj.channel) { [string]$bodyObj.channel } else { "sms" }
                        subject = if ($bodyObj.subject) { [string]$bodyObj.subject } else { "Confirmation commande Difonsé" }
                        message = if ($bodyObj.message) { [string]$bodyObj.message } else { "" }
                        status = "SENT"
                        is_read = $false
                        created_at = [DateTime]::UtcNow.ToString("o")
                    }
                    Helper-SupabasePost "notifications" $row
                    Helper-LogActivity "platform" $row.recipient_name "NOTIFICATION_SENT" ("Notification " + $row.recipient_role.ToUpper() + " envoyée pour " + $row.order_id) 0 "mark_email_read"
                    $respObj = @{ success = $true; notification = $row }
                }
            }
            # 21. POST /api/admin/login (Authentification sécurisée Super Admin)
            elseif ($rawPath -eq "/api/admin/login" -and $request.HttpMethod -eq "POST") {
                $expectedUser = if ($env:ADMIN_USERNAME) { $env:ADMIN_USERNAME } else { "admin@difonse.sn" }
                $expectedPass = [string]$env:ADMIN_PASSWORD
                $uIn = if ($bodyObj -and $bodyObj.username) { ([string]$bodyObj.username).Trim().ToLower() } else { "" }
                $pIn = if ($bodyObj -and $bodyObj.password) { [string]$bodyObj.password } else { "" }

                if (-not $expectedPass) {
                    $response.StatusCode = 503
                    $respObj = @{ success = $false; error = "Connexion admin désactivée : la variable ADMIN_PASSWORD n'est pas configurée sur le serveur." }
                } elseif (($uIn -eq $expectedUser.ToLower() -or $uIn -eq "superadmin") -and $pIn -ceq $expectedPass) {
                    $tok = Helper-NewAdminToken
                    Helper-LogActivity "platform" $uIn "ADMIN_LOGIN" ("Connexion Super Admin authentifiée : " + $uIn) 0 "admin_panel_settings"
                    $respObj = @{ success = $true; token = $tok; admin = @{ username = $expectedUser; role = "SUPER_ADMIN" } }
                } else {
                    $response.StatusCode = 401
                    $respObj = @{ success = $false; error = "Identifiant ou mot de passe Super Admin incorrect." }
                }
            }
            # 22. POST /api/voice-search (Module Recherche Vocale §2 - §6)
            elseif ($rawPath -eq "/api/voice-search" -and $request.HttpMethod -eq "POST") {
                $swTimer = [System.Diagnostics.Stopwatch]::StartNew()
                $buyerName = if ($bodyObj -and $bodyObj.buyerName) { [string]$bodyObj.buyerName } else { "Acheteur" }
                $sessionId = if ($bodyObj -and $bodyObj.sessionId) { [string]$bodyObj.sessionId } else { "vsess_" + [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
                $durationMs = if ($bodyObj -and $null -ne $bodyObj.durationMs) { [Math]::Min(20000, [Math]::Max(0, [int]$bodyObj.durationMs)) } else { 0 }

                Helper-LogActivity "buyer" $buyerName "VOICE_SEARCH_STARTED" ("Recherche vocale démarrée (" + [Math]::Round($durationMs / 1000.0) + "s)") 0 "mic"

                $ds = Voice-LoadDataset
                $transcript = if ($bodyObj -and $bodyObj.simulatedText) { ([string]$bodyObj.simulatedText).Trim() } elseif ($bodyObj -and $bodyObj.transcript) { ([string]$bodyObj.transcript).Trim() } else { "" }
                $asrProvider = if ($ds.settings -and $ds.settings.asr_mode) { [string]$ds.settings.asr_mode } else { "simulated" }

                $thH = if ($ds.settings -and $ds.settings.threshold_high) { [double]$ds.settings.threshold_high } else { 0.85 }
                $thM = if ($ds.settings -and $ds.settings.threshold_medium) { [double]$ds.settings.threshold_medium } else { 0.60 }
                $ext = Voice-ExtractCriteria $transcript $ds.partTerms $ds.vehicleModels $thH $thM

                if (-not $ext.vehicle.model -and -not $ext.vehicle.brand -and $bodyObj -and $bodyObj.defaultVehicle) {
                    $defExt = Voice-ExtractCriteria ([string]$bodyObj.defaultVehicle) @() $ds.vehicleModels $thH $thM
                    if ($defExt.vehicle.brand -or $defExt.vehicle.model) {
                        $ext.vehicle.brand = $defExt.vehicle.brand
                        $ext.vehicle.model = $defExt.vehicle.model
                        if (-not $ext.vehicle.year -and $defExt.vehicle.year) { $ext.vehicle.year = $defExt.vehicle.year }
                    }
                }

                # Filtrage intelligent catalogue produits (nom canonique + synonymes du lexique + classement exact/véhicule/pièce)
                $supaProds = Helper-SupabaseGet "products?select=*&order=created_at.desc"
                $catalog = if ($supaProds -and @($supaProds).Count -gt 0) { @($supaProds) } else { @((Helper-ReadJsonFile "products.json") | ConvertFrom-Json | ForEach-Object { $_ }) }
                $matchedResults = @()
                if ($ext.decision -ne "FAILED" -and $ext.part) {
                    $phraseSet = New-Object 'System.Collections.Generic.HashSet[string]'
                    $addPhrase = {
                        param([string]$txt)
                        $nFull = Voice-NormalizeText $txt
                        $nNoStop = Voice-StripStopwords $nFull
                        if ($nFull.Length -ge 3) { [void]$phraseSet.Add($nFull) }
                        if ($nNoStop.Length -ge 3) { [void]$phraseSet.Add($nNoStop) }
                    }
                    & $addPhrase $ext.part.label
                    if ($ext.part.matchedVariantText) { & $addPhrase $ext.part.matchedVariantText }
                    $termObj = $ds.partTerms | Where-Object { $_.id -eq $ext.part.id -or $_.code -eq $ext.part.code } | Select-Object -First 1
                    if ($termObj -and $termObj.variants) {
                        foreach ($vv in @($termObj.variants)) {
                            if (-not $vv.status -or $vv.status -eq 'VALIDEE') { & $addPhrase ([string]$vv.text) }
                        }
                    }
                    $phraseArr = @($phraseSet)
                    $vBrand = if ($ext.vehicle.brand) { Voice-NormalizeText $ext.vehicle.brand } else { "" }
                    $vModel = if ($ext.vehicle.model) { Voice-NormalizeText $ext.vehicle.model } else { "" }
                    $vYear = if ($ext.vehicle.year) { [string]$ext.vehicle.year } else { "" }
                    $hasVehConstraint = [bool]($vBrand -or $vModel -or $vYear)

                    $scored = New-Object System.Collections.ArrayList
                    foreach ($prod in $catalog) {
                        $pn = Voice-NormalizeText (([string]$prod.name) + " " + ([string]$prod.oem))
                        $pnNoStop = Voice-StripStopwords $pn
                        $pv = Voice-NormalizeText (([string]$prod.vehicle) + " " + ([string]$prod.compatible_car) + " " + ([string]$prod.compatibleCar) + " " + ([string]$prod.name))
                        $pTermId = if ($prod.part_term_id) { [string]$prod.part_term_id } elseif ($prod.partTermId) { [string]$prod.partTermId } else { "" }
                        $pTermCode = if ($prod.part_term_code) { [string]$prod.part_term_code } elseif ($prod.partTermCode) { [string]$prod.partTermCode } else { "" }
                        $direct = ($ext.part.id -and $pTermId -eq [string]$ext.part.id) -or ($ext.part.code -and $pTermCode -eq [string]$ext.part.code)
                        $otherTerm = (-not $direct) -and (($ext.part.id -and $pTermId -and $pTermId -ne [string]$ext.part.id) -or ($ext.part.code -and $pTermCode -and $pTermCode -ne [string]$ext.part.code))
                        $txtOk = $false
                        if (-not $direct -and -not $otherTerm) {
                            foreach ($ph in $phraseArr) {
                                if ((" " + $pn + " ").Contains(" " + $ph + " ") -or (" " + $pnNoStop + " ").Contains(" " + $ph + " ")) { $txtOk = $true; break }
                            }
                            if (-not $txtOk -and $prod.name) {
                                $inf = Voice-ExtractCriteria ([string]$prod.name) $ds.partTerms @() 0.80 0.68
                                if ($inf -and $inf.part -and (($ext.part.id -and [string]$inf.part.id -eq [string]$ext.part.id) -or ($ext.part.code -and [string]$inf.part.code -eq [string]$ext.part.code))) {
                                    $txtOk = $true
                                }
                            }
                        }
                        if (-not ($direct -or $txtOk)) { continue }

                        $vehStrict = $true; $vehOk = $true
                        if ($vModel -or $vBrand) {
                            $hasM = if ($vModel) { $pv.Contains($vModel) } else { $false }
                            $hasB = if ($vBrand) { $pv.Contains($vBrand) } else { $false }
                            $vehOk = $hasM -or $hasB
                            $vehStrict = $hasM -or ((-not $vModel) -and $hasB)
                        }
                        $yrOk = $true
                        if ($vYear -and $pv) {
                            if ($pv.Contains($vYear)) { $yrOk = $true }
                            elseif ($pv -match '(\d{4})\s*[-/]\s*(\d{4})') { $yrOk = ([int]$vYear -ge [int]$Matches[1] -and [int]$vYear -le [int]$Matches[2]) }
                            else { $yrOk = ($pv -notmatch '\b(19\d\d|20\d\d)\b') }
                        }

                        $rank = 1; $lvl = "part_only"
                        if (-not $hasVehConstraint) { $rank = 3; $lvl = "exact" }
                        elseif ($vehStrict -and $yrOk) { $rank = 3; $lvl = "exact" }
                        elseif ($vehOk) { $rank = 2; $lvl = "part_vehicle" }

                        Helper-SetProp $prod "_voiceRank" $rank
                        Helper-SetProp $prod "_voiceMatchLevel" $lvl
                        [void]$scored.Add($prod)
                    }
                    $matchedResults = @($scored | Sort-Object -Property @{Expression='_voiceRank'; Descending=$true}, @{Expression='stock'; Descending=$true})
                }

                $swTimer.Stop()
                $latencyMs = [int]$swTimer.ElapsedMilliseconds
                $vsId = "vs_" + [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() + "_" + (Get-Random -Minimum 100 -Maximum 999)
                $initOutcome = if ($ext.decision -eq "FAILED") { "ECHEC" } else { "ABANDONNEE" }

                $vsRow = @{
                    id = $vsId
                    user_id = if ($bodyObj -and $bodyObj.userId) { [string]$bodyObj.userId } else { $null }
                    session_id = $sessionId
                    buyer_name = $buyerName
                    buyer_phone = if ($bodyObj -and $bodyObj.buyerPhone) { [string]$bodyObj.buyerPhone } else { $null }
                    audio_url = if ($bodyObj -and $bodyObj.audioUrl) { [string]$bodyObj.audioUrl } elseif ($bodyObj -and $bodyObj.audioBase64) { [string]$bodyObj.audioBase64 } else { $null }
                    duration_ms = $durationMs
                    transcript = $transcript
                    asr_provider = $asrProvider
                    detected_part_term_id = if ($ext.part) { $ext.part.id } else { $null }
                    detected_part_label = if ($ext.part) { $ext.part.label } else { $null }
                    part_score = $ext.confidence
                    detected_brand = $ext.vehicle.brand
                    detected_model = $ext.vehicle.model
                    detected_year = $ext.vehicle.year
                    vehicle_score = $ext.vehicle.score
                    outcome = $initOutcome
                    unrecognized_tokens = (@($ext.unrecognizedTokens) -join ',')
                    latency_ms = $latencyMs
                    created_at = [DateTime]::UtcNow.ToString("o")
                }
                Helper-SupabasePost "voice_searches" $vsRow

                if ($ext.decision -eq "FAILED") {
                    Helper-LogActivity "buyer" $buyerName "VOICE_SEARCH_FAILED" ("Recherche vocale non reconnue : « " + $transcript + " » (score: " + $ext.confidence + ")") 0 "mic_off"
                } else {
                    $vehStr = (@($ext.vehicle.brand, $ext.vehicle.model, $ext.vehicle.year) | Where-Object { $_ }) -join ' '
                    Helper-LogActivity "buyer" $buyerName "VOICE_SEARCH_TRANSCRIBED" ("Transcription : « " + $transcript + " » -> " + $ext.part.label + " (" + [Math]::Round($ext.part.score * 100) + "%)" + $(if ($vehStr) { " · " + $vehStr } else { "" })) 0 "graphic_eq"
                }

                $respObj = @{
                    success = $true
                    voiceSearchId = $vsId
                    transcript = $transcript
                    asrProvider = $asrProvider
                    latencyMs = $latencyMs
                    decision = $ext.decision
                    thresholds = $ext.thresholds
                    confidence = $ext.confidence
                    part = $ext.part
                    vehicle = $ext.vehicle
                    alternatives = $ext.alternatives
                    unrecognizedTokens = $ext.unrecognizedTokens
                    results = $matchedResults
                }
            }
            # 23. POST /api/voice-search/outcome
            elseif ($rawPath -eq "/api/voice-search/outcome" -and $request.HttpMethod -eq "POST") {
                $vsId = if ($bodyObj -and $bodyObj.voiceSearchId) { [string]$bodyObj.voiceSearchId } elseif ($bodyObj -and $bodyObj.id) { [string]$bodyObj.id } else { "" }
                $outcome = if ($bodyObj -and $bodyObj.outcome) { ([string]$bodyObj.outcome).ToUpper() } else { "CONFIRMEE" }
                $finalTermId = if ($bodyObj -and $bodyObj.finalPartTermId) { $bodyObj.finalPartTermId } else { $null }
                $finalLabel = if ($bodyObj -and $bodyObj.finalPartLabel) { [string]$bodyObj.finalPartLabel } else { $null }
                $clickedPartId = if ($bodyObj -and $bodyObj.clickedPartId) { [string]$bodyObj.clickedPartId } else { $null }
                $buyerName = if ($bodyObj -and $bodyObj.buyerName) { [string]$bodyObj.buyerName } else { "Acheteur" }

                $patch = @{ outcome = $outcome }
                if ($finalTermId) { $patch["final_part_term_id"] = $finalTermId }
                if ($finalLabel) { $patch["final_part_label"] = $finalLabel }
                if ($clickedPartId) { $patch["clicked_part_id"] = $clickedPartId }
                if ($vsId) { Helper-SupabasePatch ("voice_searches?id=eq." + [Uri]::EscapeDataString($vsId)) $patch }

                $targetVs = $null
                if ($vsId) {
                    $vsList = Helper-SupabaseGet ("voice_searches?select=*&id=eq." + [Uri]::EscapeDataString($vsId))
                    if ($vsList -and @($vsList).Count -gt 0) { $targetVs = @($vsList)[0] }
                }

                # Incrément hits sur variante validée
                if ($outcome -eq "CONFIRMEE" -and $bodyObj -and $bodyObj.matchedVariantId) {
                    $vRows = Helper-SupabaseGet ("part_term_variants?select=id,hits&id=eq." + [Uri]::EscapeDataString([string]$bodyObj.matchedVariantId))
                    if ($vRows -and @($vRows).Count -gt 0) {
                        $h = [int]@($vRows)[0].hits + 1
                        Helper-SupabasePatch ("part_term_variants?id=eq." + [Uri]::EscapeDataString([string]$bodyObj.matchedVariantId)) @{ hits = $h }
                    }
                }

                # Suggestion automatique variante si correction (§5.3 & §8 #5)
                $suggestedVar = $null
                if ($outcome -eq "CORRIGEE" -and $finalTermId) {
                    $phrase = if ($bodyObj -and $bodyObj.suggestedPhrase) { ([string]$bodyObj.suggestedPhrase).Trim() } else { "" }
                    if (-not $phrase -and $targetVs) {
                        $rawU = [string]$targetVs.unrecognized_tokens
                        $uToks = if ($rawU) { @($rawU.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ }) } else { @() }
                        $phrase = if ($uToks.Count -gt 0) { $uToks -join ' ' } else { ([string]$targetVs.transcript).Trim() }
                    }
                    $normPhrase = Voice-NormalizeText $phrase
                    if ($normPhrase -and $normPhrase.Length -ge 2) {
                        $ex = Helper-SupabaseGet ("part_term_variants?select=id&part_term_id=eq." + [Uri]::EscapeDataString([string]$finalTermId) + "&normalized=eq." + [Uri]::EscapeDataString($normPhrase))
                        if (-not $ex -or @($ex).Count -eq 0) {
                            $ins = Helper-SupabasePostReturn "part_term_variants" @{
                                part_term_id = $finalTermId
                                text = $phrase
                                normalized = $normPhrase
                                source = "APPRIS"
                                language = "AUTRE"
                                status = "A_VALIDER"
                                hits = 0
                            }
                            if ($ins -and @($ins).Count -gt 0) { $suggestedVar = @($ins)[0] }
                            Helper-LogActivity "platform" $buyerName "LEXICON_VARIANT_SUGGESTED" ("Nouvelle variante suggérée pour « " + $finalLabel + " » : « " + $phrase + " » (à valider)") 0 "auto_fix_high"
                        }
                    }
                }

                if ($outcome -eq "CONFIRMEE") {
                    Helper-LogActivity "buyer" $buyerName "VOICE_SEARCH_CONFIRMED" ("Recherche vocale confirmée : " + $(if ($finalLabel) { $finalLabel } elseif ($targetVs) { $targetVs.detected_part_label } else { "Pièce" })) 0 "check_circle"
                } elseif ($outcome -eq "CORRIGEE") {
                    Helper-LogActivity "buyer" $buyerName "VOICE_SEARCH_CORRECTED" ("Correction acheteur -> « " + $finalLabel + " »") 0 "edit_note"
                }

                $respObj = @{ success = $true; outcome = $outcome; suggestedVariant = $suggestedVar }
            }
            # 24. GET & POST /api/voice-demands
            elseif ($rawPath -eq "/api/voice-demands" -and $request.HttpMethod -eq "GET") {
                $dems = Helper-SupabaseGet "voice_demands?select=*&order=created_at.desc&limit=100"
                $respObj = if ($dems) { @($dems) } else { @() }
            }
            elseif ($rawPath -eq "/api/voice-demands" -and $request.HttpMethod -eq "POST") {
                $dem = @{
                    id = "vdem_" + [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() + "_" + (Get-Random -Minimum 100 -Maximum 999)
                    voice_search_id = if ($bodyObj -and $bodyObj.voiceSearchId) { [string]$bodyObj.voiceSearchId } else { $null }
                    buyer_name = if ($bodyObj -and $bodyObj.buyerName) { [string]$bodyObj.buyerName } else { "Acheteur Difonsé" }
                    buyer_phone = if ($bodyObj -and $bodyObj.buyerPhone) { [string]$bodyObj.buyerPhone } else { "" }
                    vehicle_label = if ($bodyObj -and $bodyObj.vehicleText) { [string]$bodyObj.vehicleText } else { "" }
                    part_label = if ($bodyObj -and $bodyObj.partNotes) { [string]$bodyObj.partNotes } else { "" }
                    year_label = if ($bodyObj -and $bodyObj.yearLabel) { [string]$bodyObj.yearLabel } else { "" }
                    transcript = if ($bodyObj -and $bodyObj.transcript) { [string]$bodyObj.transcript } else { "" }
                    audio_url = if ($bodyObj -and $bodyObj.audioUrl) { [string]$bodyObj.audioUrl } elseif ($bodyObj -and $bodyObj.audioBase64) { [string]$bodyObj.audioBase64 } else { $null }
                    status = "OUVERTE"
                    created_at = [DateTime]::UtcNow.ToString("o")
                }
                Helper-SupabasePost "voice_demands" $dem
                if ($dem.voice_search_id) {
                    Helper-SupabasePatch ("voice_searches?id=eq." + [Uri]::EscapeDataString($dem.voice_search_id)) @{ outcome = "DEMANDE_PUBLIEE" }
                }
                Helper-LogActivity "buyer" $dem.buyer_name "VOICE_DEMAND_PUBLISHED" ("Demande publiée avec message vocal : « " + $(if ($dem.transcript) { $dem.transcript } else { "Audio joint" }) + " »") 0 "campaign"
                $respObj = @{ success = $true; demand = $dem }
            }
            # 25. GET /api/lexicon
            elseif ($rawPath -eq "/api/lexicon" -and $request.HttpMethod -eq "GET") {
                $ds = Voice-LoadDataset $true
                $respObj = @{ partTerms = $ds.partTerms; vehicleModels = $ds.vehicleModels; settings = $ds.settings }
            }
            # 26. POST /api/lexicon/term
            elseif ($rawPath -eq "/api/lexicon/term" -and $request.HttpMethod -eq "POST") {
                $script:VoiceDatasetCache = $null
                $action = if ($bodyObj -and $bodyObj.action) { [string]$bodyObj.action } else { "upsert" }
                $saved = $null
                if ($action -eq "toggle" -and $bodyObj.id) {
                    Helper-SupabasePatch ("part_terms?id=eq." + [Uri]::EscapeDataString([string]$bodyObj.id)) @{ is_active = [bool]$bodyObj.isActive }
                } else {
                    $code = if ($bodyObj.code) { ([string]$bodyObj.code).Trim().ToUpper() } else { "P" + (Get-Random -Minimum 101 -Maximum 999) }
                    $cname = ([string]$bodyObj.canonicalName).Trim()
                    $cat = if ($bodyObj.categoryId) { ([string]$bodyObj.categoryId).Trim() } else { "divers" }
                    $payload = @{ code = $code; category_id = $cat; canonical_name = $cname; is_active = ($bodyObj.isActive -ne $false) }
                    if ($bodyObj.id) {
                        Helper-SupabasePatch ("part_terms?id=eq." + [Uri]::EscapeDataString([string]$bodyObj.id)) $payload
                        $saved = $payload
                    } else {
                        $ins = Helper-SupabasePostReturn "part_terms?on_conflict=code" $payload "resolution=merge-duplicates,return=representation"
                        if ($ins -and @($ins).Count -gt 0) {
                            $saved = @($ins)[0]
                            $norm = Voice-NormalizeText $cname
                            Helper-SupabasePost "part_term_variants" @{ part_term_id = $saved.id; text = $cname; normalized = $norm; source = "ADMIN"; language = "FR"; status = "VALIDEE"; hits = 0 }
                        }
                    }
                }
                Helper-LogActivity "platform" "Super Admin" "ADMIN_LEXICON_UPDATED" ("Lexique mis à jour (" + $action + ") : " + $(if ($bodyObj.canonicalName) { $bodyObj.canonicalName } else { $bodyObj.id })) 0 "menu_book"
                $respObj = @{ success = $true; term = $saved }
            }
            # 27. POST /api/lexicon/variant
            elseif ($rawPath -eq "/api/lexicon/variant" -and $request.HttpMethod -eq "POST") {
                $script:VoiceDatasetCache = $null
                $action = if ($bodyObj -and $bodyObj.action) { [string]$bodyObj.action } else { "create" }
                $saved = $null
                if ($action -eq "validate" -and $bodyObj.id) {
                    Helper-SupabasePatch ("part_term_variants?id=eq." + [Uri]::EscapeDataString([string]$bodyObj.id)) @{ status = "VALIDEE" }
                    $rows = Helper-SupabaseGet ("part_term_variants?select=*&id=eq." + [Uri]::EscapeDataString([string]$bodyObj.id))
                    if ($rows -and @($rows).Count -gt 0) { $saved = @($rows)[0] }
                    Helper-LogActivity "platform" "Super Admin" "LEXICON_VARIANT_VALIDATED" ("Variante validée : « " + $(if ($saved) { $saved.text } else { $bodyObj.id }) + " »") 0 "verified"
                } elseif ($action -eq "reject" -and $bodyObj.id) {
                    Helper-SupabasePatch ("part_term_variants?id=eq." + [Uri]::EscapeDataString([string]$bodyObj.id)) @{ status = "DESACTIVEE" }
                    Helper-LogActivity "platform" "Super Admin" "ADMIN_LEXICON_UPDATED" ("Variante désactivée (" + $bodyObj.id + ")") 0 "block"
                } elseif ($action -eq "delete" -and $bodyObj.id) {
                    Helper-SupabaseDelete ("part_term_variants?id=eq." + [Uri]::EscapeDataString([string]$bodyObj.id))
                    Helper-LogActivity "platform" "Super Admin" "ADMIN_LEXICON_UPDATED" ("Variante supprimée (" + $bodyObj.id + ")") 0 "delete"
                } else {
                    $txt = ([string]$bodyObj.text).Trim()
                    $norm = Voice-NormalizeText $txt
                    $ins = Helper-SupabasePostReturn "part_term_variants" @{
                        part_term_id = $bodyObj.partTermId
                        text = $txt
                        normalized = $norm
                        source = if ($bodyObj.source) { [string]$bodyObj.source } else { "ADMIN" }
                        language = if ($bodyObj.language) { [string]$bodyObj.language } else { "FR" }
                        status = if ($bodyObj.status) { [string]$bodyObj.status } else { "VALIDEE" }
                        hits = 0
                    }
                    if ($ins -and @($ins).Count -gt 0) { $saved = @($ins)[0] }
                    Helper-LogActivity "platform" "Super Admin" "ADMIN_LEXICON_UPDATED" ("Nouvelle variante ajoutée : « " + $txt + " »") 0 "add_circle"
                }
                $respObj = @{ success = $true; variant = $saved }
            }
            # 28. GET /api/lexicon/export-csv
            elseif ($rawPath -eq "/api/lexicon/export-csv" -and $request.HttpMethod -eq "GET") {
                $ds = Voice-LoadDataset
                $lines = New-Object System.Collections.ArrayList
                [void]$lines.Add("id;categorie;nom_canonique;synonymes_et_variantes")
                foreach ($t in @($ds.partTerms)) {
                    $vVal = @($t.variants | Where-Object { -not $_.status -or $_.status -eq 'VALIDEE' })
                    $syn = (@($vVal | ForEach-Object { $_.text }) -join '|')
                    [void]$lines.Add("$($t.code);$($t.category_id);$($t.canonical_name);$syn")
                }
                $csvOut = ($lines -join "`n")
                $response.ContentType = "text/csv; charset=utf-8"
                $response.AddHeader("Content-Disposition", 'attachment; filename="difonse-lexique-pieces-v1.csv"')
                $bytes = [System.Text.Encoding]::UTF8.GetBytes($csvOut)
                $response.ContentLength64 = $bytes.Length
                $response.OutputStream.Write($bytes, 0, $bytes.Length)
                $response.Close()
                continue
            }
            # 29. POST /api/lexicon/import-csv
            elseif ($rawPath -eq "/api/lexicon/import-csv" -and $request.HttpMethod -eq "POST") {
                $script:VoiceDatasetCache = $null
                $csvText = if ($bodyObj -and $bodyObj.csv) { ([string]$bodyObj.csv).Trim() } else { "" }
                $termsCount = 0; $varsCount = 0
                foreach ($line in ($csvText -split "`r?`n")) {
                    $l = $line.Trim()
                    $lowL = $l.ToLower()
                    if ([string]::IsNullOrWhiteSpace($l) -or $lowL.StartsWith("code;") -or $lowL.StartsWith("id;")) { continue }
                    $cols = $l.Split(';')
                    if ($cols.Count -lt 3) { continue }
                    $code = $cols[0].Trim(); $cat = $cols[1].Trim(); $cname = $cols[2].Trim()
                    if (-not $code -or -not $cname) { continue }
                    $ins = Helper-SupabasePostReturn "part_terms?on_conflict=code" @{ code=$code; category_id=$cat; canonical_name=$cname; is_active=$true } "resolution=merge-duplicates,return=representation"
                    if ($ins -and @($ins).Count -gt 0) {
                        $tId = @($ins)[0].id; $termsCount++
                        $pairs = @( @{ lang="FR"; idx=3 }, @{ lang="WO"; idx=4 }, @{ lang="AUTRE"; idx=5 } )
                        foreach ($p in $pairs) {
                            if ($cols.Count -gt $p.idx -and $cols[$p.idx]) {
                                foreach ($vt in ($cols[$p.idx] -split '\|')) {
                                    $vTrim = $vt.Trim()
                                    if ($vTrim) {
                                        $vNorm = Voice-NormalizeText $vTrim
                                        if ($vNorm) {
                                            Helper-SupabasePost "part_term_variants" @{ part_term_id=$tId; text=$vTrim; normalized=$vNorm; source="ADMIN"; language=$p.lang; status="VALIDEE"; hits=0 }
                                            $varsCount++
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Helper-LogActivity "platform" "Super Admin" "ADMIN_LEXICON_UPDATED" ("Import CSV lexique : " + $termsCount + " pièces, " + $varsCount + " variantes") 0 "upload_file"
                $respObj = @{ success = $true; termsImported = $termsCount; variantsImported = $varsCount }
            }
            # 30. GET /api/voice-analytics
            elseif ($rawPath -eq "/api/voice-analytics" -and $request.HttpMethod -eq "GET") {
                $searches = Helper-SupabaseGet "voice_searches?select=*&order=created_at.desc&limit=200"
                $demands = Helper-SupabaseGet "voice_demands?select=*&order=created_at.desc&limit=100"
                $sets = Helper-SupabaseGet "voice_settings?select=*&id=eq.default"
                $searchesArr = if ($searches) { @($searches) } else { @() }
                $demandsArr = if ($demands) { @($demands) } else { @() }
                $settingsObj = if ($sets -and @($sets).Count -gt 0) { @($sets)[0] } else { [PSCustomObject]@{ id='default'; threshold_high=0.85; threshold_medium=0.60; audio_retention_days=90; asr_mode='simulated' } }

                $tot = $searchesArr.Count
                $confC = @($searchesArr | Where-Object { $_.outcome -eq 'CONFIRMEE' }).Count
                $corrC = @($searchesArr | Where-Object { $_.outcome -eq 'CORRIGEE' }).Count
                $failC = @($searchesArr | Where-Object { $_.outcome -eq 'ECHEC' -or $_.outcome -eq 'DEMANDE_PUBLIEE' }).Count
                $sumLat = 0; foreach ($s in $searchesArr) { $sumLat += [int]$s.latency_ms }
                $avgLat = if ($tot -gt 0) { [int][Math]::Round($sumLat / [double]$tot) } else { 0 }

                $cutoff = [DateTime]::UtcNow.AddDays(-7)
                $tokCounts = @{}
                foreach ($s in $searchesArr) {
                    $dt = [DateTime]::MinValue
                    if ($s.created_at) { [void][DateTime]::TryParse([string]$s.created_at, [ref]$dt) }
                    if ($dt -ge $cutoff -and $s.unrecognized_tokens) {
                        $rawU = [string]$s.unrecognized_tokens
                        foreach ($tk in @($rawU.Split(','))) {
                            $cl = ([string]$tk).Trim().ToLower()
                            if ($cl.Length -ge 3) {
                                if (-not $tokCounts.ContainsKey($cl)) { $tokCounts[$cl] = 0 }
                                $tokCounts[$cl]++
                            }
                        }
                    }
                }
                $topUnrec = @($tokCounts.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 20 | ForEach-Object { [PSCustomObject]@{ word=$_.Key; count=$_.Value } })

                $respObj = @{
                    kpis = @{
                        total = $tot
                        confirmedCount = $confC
                        correctedCount = $corrC
                        failedCount = $failC
                        successRate = if ($tot -gt 0) { [int][Math]::Round(($confC * 100.0) / $tot) } else { 0 }
                        correctionRate = if ($tot -gt 0) { [int][Math]::Round(($corrC * 100.0) / $tot) } else { 0 }
                        failureRate = if ($tot -gt 0) { [int][Math]::Round(($failC * 100.0) / $tot) } else { 0 }
                        avgLatencyMs = $avgLat
                        demandsCount = $demandsArr.Count
                    }
                    settings = $settingsObj
                    searches = $searchesArr
                    demands = $demandsArr
                    topUnrecognized = $topUnrec
                }
            }
            # 31. POST /api/voice-settings
            elseif ($rawPath -eq "/api/voice-settings" -and $request.HttpMethod -eq "POST") {
                $script:VoiceDatasetCache = $null
                $thH = if ($null -ne $bodyObj.threshold_high) { [double]$bodyObj.threshold_high } elseif ($null -ne $bodyObj.thresholdHigh) { [double]$bodyObj.thresholdHigh } else { 0.85 }
                $thM = if ($null -ne $bodyObj.threshold_medium) { [double]$bodyObj.threshold_medium } elseif ($null -ne $bodyObj.thresholdMedium) { [double]$bodyObj.thresholdMedium } else { 0.60 }
                $ret = if ($null -ne $bodyObj.audio_retention_days) { [int]$bodyObj.audio_retention_days } elseif ($null -ne $bodyObj.audioRetentionDays) { [int]$bodyObj.audioRetentionDays } else { 90 }
                $mode = if ($bodyObj.asr_mode) { [string]$bodyObj.asr_mode } elseif ($bodyObj.asrMode) { [string]$bodyObj.asrMode } else { "simulated" }

                $upd = @{
                    id = "default"
                    threshold_high = [Math]::Min(0.99, [Math]::Max(0.50, $thH))
                    threshold_medium = [Math]::Min(0.95, [Math]::Max(0.20, $thM))
                    audio_retention_days = [Math]::Min(365, [Math]::Max(1, $ret))
                    asr_mode = $mode
                    updated_at = [DateTime]::UtcNow.ToString("o")
                }
                Helper-SupabasePost "voice_settings?on_conflict=id" $upd
                Helper-LogActivity "platform" "Super Admin" "ADMIN_LEXICON_UPDATED" ("Paramètres vocaux mis à jour (Seuils: " + $upd.threshold_high + "/" + $upd.threshold_medium + ", Rétention: " + $upd.audio_retention_days + "j, ASR: " + $upd.asr_mode + ")") 0 "tune"
                $respObj = @{ success = $true; settings = $upd }
            } else {
                $response.StatusCode = 404
                $respObj = @{ error = "Route API introuvable: $rawPath" }
            }

            # Return JSON response
            if ($request.HttpMethod -eq "GET" -and $response.StatusCode -eq 200 -and $script:ListRoutes -contains $rawPath) {
                $jsonOut = ConvertTo-Json -InputObject @($respObj | Where-Object { $null -ne $_ }) -Depth 8
            } else {
                $jsonOut = $respObj | ConvertTo-Json -Depth 8
            }
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($jsonOut)
            $response.ContentLength64 = $bytes.Length
            $response.OutputStream.Write($bytes, 0, $bytes.Length)
            $response.Close()
            continue
        }

        # ----------------- STATIC FILE SERVER -----------------
        $relPath = $rawPath.TrimStart('/')
        if ([string]::IsNullOrWhiteSpace($relPath)) {
            $relPath = "index.html"
        } elseif ($relPath -eq "admin" -or $relPath -eq "admin/lexique" -or $relPath -eq "admin/recherche-vocale") {
            $relPath = "admin.html"
        }
        $relPath = $relPath.Replace('/', [System.IO.Path]::DirectorySeparatorChar)
        $filePath = Join-Path $baseDir $relPath

        if (Test-Path -LiteralPath $filePath -PathType Leaf) {
            $bytes = [System.IO.File]::ReadAllBytes($filePath)
            $ext = [System.IO.Path]::GetExtension($filePath).ToLower()
            $mime = switch ($ext) {
                ".html" { "text/html; charset=utf-8" }
                ".css"  { "text/css; charset=utf-8" }
                ".js"   { "application/javascript; charset=utf-8" }
                ".png"  { "image/png" }
                ".jpg"  { "image/jpeg" }
                ".jpeg" { "image/jpeg" }
                ".svg"  { "image/svg+xml" }
                ".json" { "application/json; charset=utf-8" }
                ".pdf"  { "application/pdf" }
                default { "application/octet-stream" }
            }
            $response.ContentType = $mime
            $response.ContentLength64 = $bytes.Length
            $response.OutputStream.Write($bytes, 0, $bytes.Length)
        } else {
            $response.StatusCode = 404
            $msg = [System.Text.Encoding]::UTF8.GetBytes("Fichier non trouve: $relPath")
            $response.ContentLength64 = $msg.Length
            $response.OutputStream.Write($msg, 0, $msg.Length)
        }
        $response.Close()
    } catch {
        Write-Output "SERVER_ERROR: $($_.Exception.Message)"
        if ($null -ne $context -and $null -ne $context.Response) {
            try {
                $context.Response.StatusCode = 500
                $context.Response.Close()
            } catch {}
        }
    }
}
