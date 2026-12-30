# Mgg.RowWriter.psm1 - writes the rows of an open data reader as CSV text, fast (docs\export.md, "Speed").
# Two routes give the same bytes:
#   compiled     a small C# class (the text below, compiled once per process with Add-Type; nothing binary is stored in the repository). It walks
#                the reader and builds the CSV text a chunk of 2,000 rows at a time, so PowerShell runs once per chunk, not per row or per value.
#   powershell   the same work in PowerShell: one GetValues per row into a reused array, one string array per row, no pipeline, no per-row
#                objects, the type test and the quoting test inline. Used when compilation is not available, and for the first rows of a
#                large result (see Auto below).
# The switch is the environment variable MGG_ROW_WRITER:
#   (unset) or auto   the first 20,000 rows in PowerShell, then the rest compiled. A small export never pays the compile (about half a second).
#   compiled          compile at once; the compiled route for every row. If compilation fails the PowerShell route is used (a warning is returned).
#   powershell        never compile; PowerShell only.
# Two formats, because the two callers always wrote differently and their files must not change:
#   Export      the flat export (Mgg.Export.psm1): NULL empty, integers and doubles in invariant form ('R'), a blob as hex, -NeutraliseFormulas.
#   Publisher   the csv publisher (publishers\csv.psm1): NULL empty, anything IFormattable with the invariant culture, a blob as its bytes
#               separated by spaces (what PowerShell's string conversion of a byte array gives), the quoting test of that publisher.
# Reads only the reader it is given. Never builds SQL, never opens a file.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$script:Inv = [Globalization.CultureInfo]::InvariantCulture
$script:Compiled = $null            # $null: not tried yet, $true / $false afterwards
$script:CompileError = $null
$script:AutoSwitchRows = 20000
$script:ExportQuote = [regex]::new('[,"\r\n]|^ | \z', [Text.RegularExpressions.RegexOptions]::None)
$script:PublisherSpecials = [char[]]@(',', '"', "`r", "`n")
$script:FormulaChars = "=+-@`t`r"

function Get-MggRowWriterSwitch {
    # 'auto', 'compiled' or 'powershell' from MGG_ROW_WRITER; anything else counts as auto
    $v = ([string][Environment]::GetEnvironmentVariable('MGG_ROW_WRITER')).Trim().ToLowerInvariant()
    if ($v -eq 'compiled' -or $v -eq 'powershell') { return $v }
    'auto'
}

function Initialize-MggRowWriter {
    # Compiles the C# class once per process. $true when Mgg.CsvRowChunker is available. A failure is remembered (CompileError), not thrown.
    if ($null -ne $script:Compiled) { return $script:Compiled }
    if ('Mgg.CsvRowChunker' -as [type]) { $script:Compiled = $true; return $true }
    try {
        Add-Type -ReferencedAssemblies 'System.Data.Common' -TypeDefinition @'
using System;
using System.Data.Common;
using System.Globalization;
using System.Text;
namespace Mgg {
    // Turns the rows of a reader into CSV text (RFC 4180 quoting, CRLF line ends, one field per column), a chunk of rows at a time, into a
    // StringBuilder that the caller writes to its file and clears. Mode 0 = Export (Mgg.Export.psm1), mode 1 = Publisher (publishers\csv.psm1);
    // Mgg.RowWriter.psm1 says what differs. The reader is read from where it stands.
    public sealed class CsvRowChunker {
        static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
        static readonly char[] Specials = new char[] { ',', '"', '\r', '\n' };
        const string Hex = "0123456789ABCDEF";
        readonly DbDataReader reader;
        readonly int mode, n;
        readonly bool neutralise;
        readonly long maxRows;
        readonly object[] buf;
        long written;
        bool truncated, done;

        // maxRows: at most that many rows in all, 0 = no limit; alreadyWritten counts rows written before this object took over.
        public CsvRowChunker(DbDataReader reader, int mode, bool neutralise, long maxRows, long alreadyWritten) {
            this.reader = reader; this.mode = mode; this.neutralise = neutralise; this.maxRows = maxRows; this.written = alreadyWritten;
            n = reader.FieldCount; buf = new object[n];
        }
        public bool Done { get { return done; } }
        public bool Truncated { get { return truncated; } }   // there was a row beyond maxRows
        public long Written { get { return written; } }       // rows written in all, alreadyWritten included

        // Appends up to maxChunk rows to sb; returns how many. Done is true when the reader is finished or the limit was reached.
        public int Next(StringBuilder sb, int maxChunk) {
            int here = 0;
            while (here < maxChunk) {
                if (!reader.Read()) { done = true; break; }
                if (maxRows > 0 && written >= maxRows) { truncated = true; done = true; break; }
                reader.GetValues(buf);
                for (int i = 0; i < n; i++) {
                    if (i > 0) sb.Append(',');
                    if (mode == 0) ExportField(sb, buf[i]); else PublisherField(sb, buf[i]);
                }
                sb.Append("\r\n");
                written++; here++;
            }
            return here;
        }

        void ExportField(StringBuilder sb, object v) {
            if (v == null || v is DBNull) return;
            string s;
            if (v is string) s = (string)v;
            else if (v is long) { sb.Append(((long)v).ToString(Inv)); return; }
            else if (v is int) { sb.Append(((long)(int)v).ToString(Inv)); return; }
            else if (v is double) { sb.Append(((double)v).ToString("R", Inv)); return; }
            else if (v is byte[]) {
                byte[] b = (byte[])v; char[] h = new char[b.Length * 2];
                for (int i = 0; i < b.Length; i++) { h[2 * i] = Hex[b[i] >> 4]; h[2 * i + 1] = Hex[b[i] & 15]; }
                s = new string(h);
            }
            else s = string.Format(Inv, "{0}", v);
            if (neutralise && s.Length > 0) {
                char c = s[0];
                if (c == '=' || c == '+' || c == '-' || c == '@' || c == '\t' || c == '\r') s = "'" + s;
            }
            if (s.Length == 0) return;
            if (s.IndexOfAny(Specials) >= 0 || s[0] == ' ' || s[s.Length - 1] == ' ') Quoted(sb, s); else sb.Append(s);
        }

        void PublisherField(StringBuilder sb, object v) {
            if (v == null || v is DBNull) return;
            string t;
            if (v is string) t = (string)v;
            else if (v is IFormattable) t = ((IFormattable)v).ToString(null, Inv);
            else if (v is byte[]) t = string.Join(" ", Array.ConvertAll((byte[])v, x => x.ToString(Inv)));
            else t = v.ToString();
            // StartsWith / EndsWith with a string argument: culture-sensitive, exactly as the PowerShell it replaces
            if (t.IndexOfAny(Specials) >= 0 || t.StartsWith(" ") || t.EndsWith(" ")) Quoted(sb, t); else sb.Append(t);
        }

        static void Quoted(StringBuilder sb, string s) {
            sb.Append('"');
            if (s.IndexOf('"') >= 0) sb.Append(s.Replace("\"", "\"\"")); else sb.Append(s);
            sb.Append('"');
        }
    }
}
'@
        $script:Compiled = $true
    } catch {
        $script:Compiled = $false
        $script:CompileError = $_.Exception.Message
    }
    $script:Compiled
}

function Write-MggCsvRowsPs {
    # The PowerShell route. Writes rows from the reader's current position. -StopAfter n: stop after n rows (0 = to the end), so that the
    # compiled route can take over. Returns @{ Rows; Truncated; Finished } where Rows counts the rows written by this call and Finished is
    # $false when it stopped at -StopAfter with rows left.
    param(
        [Parameter(Mandatory)]$Reader, [Parameter(Mandatory)][IO.TextWriter]$Writer, [ValidateSet('Export', 'Publisher')][string]$Format = 'Export',
        [bool]$Neutralise, [long]$MaxRows, [long]$AlreadyWritten, [long]$StopAfter
    )
    $n = $Reader.FieldCount
    $buf = [object[]]::new($n)
    $f = [string[]]::new($n)
    $inv = $script:Inv
    $rx = $script:ExportQuote
    $specials = $script:PublisherSpecials
    $formula = $script:FormulaChars
    $written = $AlreadyWritten; $here = [long]0
    $truncated = $false; $finished = $true
    $limit = if ($StopAfter -gt 0) { $StopAfter } else { [long]::MaxValue }
    if ($Format -eq 'Export') {
        while ($Reader.Read()) {
            if ($MaxRows -gt 0 -and $written -ge $MaxRows) { $truncated = $true; break }
            $null = $Reader.GetValues($buf)
            for ($i = 0; $i -lt $n; $i++) {
                $v = $buf[$i]
                if ($v -is [string]) {
                    if ($v.Length -eq 0) { $f[$i] = ''; continue }
                    if ($Neutralise -and $formula.IndexOf($v[0]) -ge 0) { $v = "'" + $v }
                    $f[$i] = if ($rx.IsMatch($v)) { '"' + $v.Replace('"', '""') + '"' } else { $v }
                }
                elseif ($v -is [long]) { $f[$i] = $v.ToString($inv) }
                elseif ($v -is [DBNull] -or $null -eq $v) { $f[$i] = '' }
                elseif ($v -is [double]) { $f[$i] = $v.ToString('R', $inv) }
                else { $f[$i] = ConvertTo-MggCsvFieldReference $v $Neutralise }
            }
            $Writer.Write([string]::Join(',', $f)); $Writer.Write("`r`n")
            $written++; $here++
            if ($here -ge $limit) { $finished = $false; break }
        }
    }
    else {
        while ($Reader.Read()) {
            if ($MaxRows -gt 0 -and $written -ge $MaxRows) { $truncated = $true; break }
            $null = $Reader.GetValues($buf)
            for ($i = 0; $i -lt $n; $i++) {
                $v = $buf[$i]
                if ($v -is [string]) { $t = $v }
                elseif ($null -eq $v -or $v -is [DBNull]) { $f[$i] = ''; continue }
                elseif ($v -is [IFormattable]) { $t = $v.ToString($null, $inv) }
                else { $t = [string]$v }
                $f[$i] = if ($t.IndexOfAny($specials) -ge 0 -or $t.StartsWith(' ') -or $t.EndsWith(' ')) { '"' + $t.Replace('"', '""') + '"' } else { $t }
            }
            $Writer.Write([string]::Join(',', $f)); $Writer.Write("`r`n")
            $written++; $here++
            if ($here -ge $limit) { $finished = $false; break }
        }
    }
    @{ Rows = $here; Truncated = $truncated; Finished = $finished }
}

function ConvertTo-MggCsvFieldReference {
    # The rare value types of the PowerShell route (a blob, a boolean, anything that is not text, integer, double or NULL): the same rules as
    # ConvertTo-MggCsvField in Mgg.Export.psm1, which stays the reference. Kept here so that this module does not depend on that one.
    param($Value, [bool]$Neutralise)
    if ($Value -is [int]) { return ([long]$Value).ToString($script:Inv) }
    if ($Value -is [byte[]]) { $s = [BitConverter]::ToString($Value).Replace('-', '') }
    else { $s = [string]::Format($script:Inv, '{0}', $Value) }
    if ($Neutralise -and $s.Length -gt 0 -and $script:FormulaChars.IndexOf($s[0]) -ge 0) { $s = "'" + $s }
    if ($s.Length -eq 0) { return '' }
    if ($script:ExportQuote.IsMatch($s)) { return '"' + $s.Replace('"', '""') + '"' }
    $s
}

function Write-MggCsvRows {
    # Writes the rows of -Reader (from its current position) to -Writer in -Format. -MaxRows: write at most that many (0 = all) and say whether there were more.
    # Returns @{ Rows; Truncated; Route = 'compiled' | 'powershell' | 'auto' (PowerShell first, then compiled); Note }.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Reader, [Parameter(Mandatory)][IO.TextWriter]$Writer,
        [ValidateSet('Export', 'Publisher')][string]$Format = 'Export',
        [switch]$NeutraliseFormulas, [long]$MaxRows
    )
    $mode = if ($Format -eq 'Export') { 0 } else { 1 }
    $switch = Get-MggRowWriterSwitch
    $note = $null
    $first = [long]0; $route = 'powershell'
    if ($switch -eq 'compiled') {
        if (Initialize-MggRowWriter) { $route = 'compiled' } else { $note = 'the compiled writer is not available (' + $script:CompileError + '); the PowerShell route was used' }
    }
    elseif ($switch -eq 'auto') {
        $r = Write-MggCsvRowsPs -Reader $Reader -Writer $Writer -Format $Format -Neutralise ([bool]$NeutraliseFormulas) -MaxRows $MaxRows -AlreadyWritten 0 -StopAfter $script:AutoSwitchRows
        if ($r.Finished) { return @{ Rows = $r.Rows; Truncated = $r.Truncated; Route = 'powershell'; Note = $null } }
        $first = $r.Rows
        if (Initialize-MggRowWriter) { $route = 'auto' } else { $note = 'the compiled writer is not available (' + $script:CompileError + '); the PowerShell route was used' }
    }
    if ($route -eq 'powershell') {
        $r = Write-MggCsvRowsPs -Reader $Reader -Writer $Writer -Format $Format -Neutralise ([bool]$NeutraliseFormulas) -MaxRows $MaxRows -AlreadyWritten $first -StopAfter 0
        return @{ Rows = ($first + $r.Rows); Truncated = $r.Truncated; Route = 'powershell'; Note = $note }
    }
    $chunker = [Mgg.CsvRowChunker]::new($Reader, $mode, [bool]$NeutraliseFormulas, $MaxRows, $first)
    $sb = [Text.StringBuilder]::new(1048576)
    while (-not $chunker.Done) {
        $null = $chunker.Next($sb, 2000)                       # 2,000 rows of text at a time: PowerShell runs once per chunk, not per row
        $Writer.Write($sb); $null = $sb.Clear()
    }
    @{ Rows = $chunker.Written; Truncated = $chunker.Truncated; Route = $route; Note = $note }
}

Export-ModuleMember -Function @('Write-MggCsvRows', 'Write-MggCsvRowsPs', 'Initialize-MggRowWriter', 'Get-MggRowWriterSwitch')
