# NameToken.ps1 - "does this text hold the machine name or the user name" as a WHOLE TOKEN. Dot-sourced by tests\Test-Demo.ps1 and tests\Test-DemoMachineFacts.ps1.
#
# A short machine name (five letters) can sit inside an ordinary word of the store (a Meta value such as "lastEventsRead"): a plain substring search then raises a false alarm.
# A name counts as found when the characters on both sides of it are not letters or digits. So a path (C:\Users\NAME\x), a UNC name (\\NAME\share), a name followed by punctuation,
# "$" (NAME$), "-" or "_" or a quote, a name at the start or end of the text, are all found; a name inside a longer word or number is not.
# Case is ignored. The same rule for bytes (UTF-8 and UTF-16LE) in Test-NameTokenAtByte, for the raw scan of the store file.

function Test-NameToken([string]$Text, [string]$Name) {
    if ([string]::IsNullOrEmpty($Text) -or [string]::IsNullOrEmpty($Name)) { return $false }
    [regex]::IsMatch($Text, '(?<![\p{L}\p{N}])' + [regex]::Escape($Name) + '(?![\p{L}\p{N}])', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
}

function Test-NameTokenAtByte([byte[]]$Bytes, [int]$Start, [int]$Length, [int]$Unit) {
    # $Unit 1 = UTF-8 (one byte per ASCII character), 2 = UTF-16LE (two bytes, the second 0 for ASCII). True when the characters before and after the match are not ASCII letters or digits.
    # A byte of 0x80 or more next to the match is part of a multi-byte letter in UTF-8 (or a non-ASCII UTF-16 unit): counted as a letter, so it is not a token edge.
    $isWord = {
        param([int]$At)
        if ($At -lt 0 -or ($At + $Unit - 1) -ge $Bytes.Length) { return $false }
        $b = $Bytes[$At]
        if ($Unit -eq 2 -and $Bytes[$At + 1] -ne 0) { return $true }
        ($b -ge 0x30 -and $b -le 0x39) -or ($b -ge 0x41 -and $b -le 0x5A) -or ($b -ge 0x61 -and $b -le 0x7A) -or $b -ge 0x80
    }
    -not (& $isWord ($Start - $Unit)) -and -not (& $isWord ($Start + $Length))
}
