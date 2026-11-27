# DeviceCapabilityValidation.ps1
# TyreScan TreadLab v0.0.1
#
# Function library. Do not run directly; it is "dot-sourced" by
# Validate-DeviceCapabilityReport.ps1 and tests\Run-Tests.ps1.
#
# Targets Windows PowerShell 5.1. No external modules, no downloads.
# Test-Json does not exist in 5.1, so this file contains a small JSON Schema
# checker. It supports ONLY the draft-07 keywords used by our schema:
#   type, enum, const, required, properties, additionalProperties (false),
#   items, minItems, minLength, maxLength, pattern, minimum, maximum, $ref
# (local "#/..." references only). Other keywords are ignored.
#
# NOTE: keep this file ASCII-only. Windows PowerShell 5.1 reads BOM-less files
# as ANSI, which would corrupt non-ASCII characters.

function Get-JsonValueType {
    param($Value)
    if ($null -eq $Value) { return 'null' }
    if ($Value -is [bool]) { return 'boolean' }
    if ($Value -is [string]) { return 'string' }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [int16] -or
        $Value -is [byte] -or $Value -is [uint32] -or $Value -is [uint64]) { return 'integer' }
    if ($Value -is [double] -or $Value -is [decimal] -or $Value -is [single]) { return 'number' }
    # Array is checked before object, and the exact PSCustomObject class is used
    # because "-is [pscustomobject]" is true for many non-object values in 5.1.
    if ($Value -is [System.Array]) { return 'array' }
    if ($Value -is [System.Management.Automation.PSCustomObject]) { return 'object' }
    return 'unknown'
}

function Test-JsonTypeMatch {
    param($Value, [string]$TypeName)
    $actual = Get-JsonValueType -Value $Value
    if ($TypeName -eq 'integer') {
        if ($actual -eq 'integer') { return $true }
        if ($actual -eq 'number') { return ([math]::Floor([double]$Value) -eq [double]$Value) }
        return $false
    }
    if ($TypeName -eq 'number') {
        return ($actual -eq 'integer' -or $actual -eq 'number')
    }
    return ($actual -eq $TypeName)
}

function Test-JsonEqual {
    param($A, $B)
    $ta = Get-JsonValueType -Value $A
    $tb = Get-JsonValueType -Value $B
    $numeric = @('integer', 'number')
    if (($numeric -contains $ta) -and ($numeric -contains $tb)) { return ([double]$A -eq [double]$B) }
    if ($ta -ne $tb) { return $false }
    if ($ta -eq 'string') { return ($A -ceq $B) }
    if ($ta -eq 'boolean') { return ($A -eq $B) }
    if ($ta -eq 'null') { return $true }
    return $false
}

function Format-JsonValue {
    param($Value)
    $t = Get-JsonValueType -Value $Value
    if ($t -eq 'null') { return 'null' }
    if ($t -eq 'string') { return ("'" + $Value + "'") }
    if ($t -eq 'boolean') { if ($Value) { return 'true' } else { return 'false' } }
    if ($t -eq 'object') { return '{object}' }
    if ($t -eq 'array') { return '[array]' }
    return [string]$Value
}

function Get-ExactProperty {
    # JSON names are case-sensitive but PowerShell property lookup is not.
    # Returns the property only if the name matches exactly, else $null.
    param($Object, [string]$Name)
    $p = $Object.PSObject.Properties[$Name]
    if ($null -ne $p -and $p.Name -ceq $Name) { return $p }
    return $null
}

function Resolve-SchemaRef {
    param($Root, [string]$Ref)
    if (-not $Ref.StartsWith('#/')) { return $null }
    $node = $Root
    foreach ($part in $Ref.Substring(2).Split('/')) {
        if ($null -eq $node) { return $null }
        $prop = $node.PSObject.Properties[$part]
        if ($null -eq $prop) { return $null }
        $node = $prop.Value
    }
    return $node
}

function Test-SchemaNode {
    # Appends human-readable problems to $ErrorList (a List[string]).
    param($Value, $Schema, $Root, [string]$Path, $ErrorList)

    if ($null -eq $Schema) { return }

    $refProp = $Schema.PSObject.Properties['$ref']
    if ($null -ne $refProp) {
        $target = Resolve-SchemaRef -Root $Root -Ref ([string]$refProp.Value)
        if ($null -eq $target) {
            $ErrorList.Add(("{0}: internal schema problem - cannot resolve reference '{1}'." -f $Path, $refProp.Value))
            return
        }
        Test-SchemaNode -Value $Value -Schema $target -Root $Root -Path $Path -ErrorList $ErrorList
        return
    }

    $actualType = Get-JsonValueType -Value $Value

    # type
    $typeProp = $Schema.PSObject.Properties['type']
    if ($null -ne $typeProp) {
        $allowed = @($typeProp.Value)
        $matched = $false
        foreach ($t in $allowed) {
            if (Test-JsonTypeMatch -Value $Value -TypeName ([string]$t)) { $matched = $true; break }
        }
        if (-not $matched) {
            $ErrorList.Add(("{0}: expected type {1} but found {2}." -f $Path, ($allowed -join ' or '), $actualType))
            return
        }
    }

    # const
    $constProp = $Schema.PSObject.Properties['const']
    if ($null -ne $constProp) {
        if (-not (Test-JsonEqual -A $Value -B $constProp.Value)) {
            $ErrorList.Add(("{0}: value {1} must be exactly {2}." -f $Path, (Format-JsonValue -Value $Value), (Format-JsonValue -Value $constProp.Value)))
        }
    }

    # enum
    $enumProp = $Schema.PSObject.Properties['enum']
    if ($null -ne $enumProp) {
        $found = $false
        $names = New-Object 'System.Collections.Generic.List[string]'
        foreach ($c in @($enumProp.Value)) {
            $names.Add((Format-JsonValue -Value $c))
            if (Test-JsonEqual -A $Value -B $c) { $found = $true }
        }
        if (-not $found) {
            $ErrorList.Add(("{0}: value {1} is not one of the allowed values: {2}." -f $Path, (Format-JsonValue -Value $Value), ($names.ToArray() -join ', ')))
        }
    }

    # string keywords
    if ($actualType -eq 'string') {
        $p = $Schema.PSObject.Properties['minLength']
        if ($null -ne $p -and $Value.Length -lt [int]$p.Value) {
            $ErrorList.Add(("{0}: text is too short ({1} characters; minimum is {2})." -f $Path, $Value.Length, $p.Value))
        }
        $p = $Schema.PSObject.Properties['maxLength']
        if ($null -ne $p -and $Value.Length -gt [int]$p.Value) {
            $ErrorList.Add(("{0}: text is too long ({1} characters; maximum is {2})." -f $Path, $Value.Length, $p.Value))
        }
        $p = $Schema.PSObject.Properties['pattern']
        if ($null -ne $p) {
            if (-not [regex]::IsMatch($Value, [string]$p.Value)) {
                $ErrorList.Add(("{0}: value {1} does not match the required format {2}." -f $Path, (Format-JsonValue -Value $Value), $p.Value))
            }
        }
    }

    # number keywords
    if ($actualType -eq 'integer' -or $actualType -eq 'number') {
        $p = $Schema.PSObject.Properties['minimum']
        if ($null -ne $p -and [double]$Value -lt [double]$p.Value) {
            $ErrorList.Add(("{0}: value {1} is below the minimum of {2}." -f $Path, $Value, $p.Value))
        }
        $p = $Schema.PSObject.Properties['maximum']
        if ($null -ne $p -and [double]$Value -gt [double]$p.Value) {
            $ErrorList.Add(("{0}: value {1} is above the maximum of {2}." -f $Path, $Value, $p.Value))
        }
    }

    # object keywords
    if ($actualType -eq 'object') {
        $reqProp = $Schema.PSObject.Properties['required']
        if ($null -ne $reqProp) {
            foreach ($name in @($reqProp.Value)) {
                if ($null -eq (Get-ExactProperty -Object $Value -Name ([string]$name))) {
                    $ErrorList.Add(("{0}: required property '{1}' is missing." -f $Path, $name))
                }
            }
        }
        $known = New-Object 'System.Collections.Generic.HashSet[string]'
        $propsProp = $Schema.PSObject.Properties['properties']
        if ($null -ne $propsProp -and $null -ne $propsProp.Value) {
            foreach ($sp in $propsProp.Value.PSObject.Properties) {
                [void]$known.Add($sp.Name)
                $child = Get-ExactProperty -Object $Value -Name $sp.Name
                if ($null -ne $child) {
                    Test-SchemaNode -Value $child.Value -Schema $sp.Value -Root $Root -Path ($Path + '.' + $sp.Name) -ErrorList $ErrorList
                }
            }
        }
        $apProp = $Schema.PSObject.Properties['additionalProperties']
        if ($null -ne $apProp -and ($apProp.Value -is [bool]) -and ($apProp.Value -eq $false)) {
            foreach ($vp in $Value.PSObject.Properties) {
                if (-not $known.Contains($vp.Name)) {
                    $ErrorList.Add(("{0}: unexpected property '{1}' is not allowed by this schema version." -f $Path, $vp.Name))
                }
            }
        }
    }

    # array keywords
    if ($actualType -eq 'array') {
        $p = $Schema.PSObject.Properties['minItems']
        if ($null -ne $p -and $Value.Count -lt [int]$p.Value) {
            $ErrorList.Add(("{0}: list has {1} item(s); minimum is {2}." -f $Path, $Value.Count, $p.Value))
        }
        $itemsProp = $Schema.PSObject.Properties['items']
        if ($null -ne $itemsProp) {
            for ($i = 0; $i -lt $Value.Count; $i++) {
                Test-SchemaNode -Value $Value[$i] -Schema $itemsProp.Value -Root $Root -Path ($Path + '[' + $i + ']') -ErrorList $ErrorList
            }
        }
    }
}

function Read-DeviceCapabilitySchema {
    # Returns the parsed schema object. Throws a readable message on failure.
    param([string]$SchemaPath)
    if (-not (Test-Path -LiteralPath $SchemaPath -PathType Leaf)) {
        throw "Schema file not found: $SchemaPath"
    }
    $full = Convert-Path -LiteralPath $SchemaPath
    $text = [System.IO.File]::ReadAllText($full)
    try {
        $schema = ConvertFrom-Json -InputObject $text
    } catch {
        throw "Schema file is not valid JSON: $($_.Exception.Message)"
    }
    if ($null -eq $schema) { throw "Schema file is empty." }
    return $schema
}

function Get-KnownCapabilityNames {
    # Reads capability names from the schema so code and schema cannot drift.
    param($Schema)
    $names = New-Object 'System.Collections.Generic.List[string]'
    $p = $Schema.PSObject.Properties['properties']
    if ($null -eq $p) { return ,@() }
    $c = $p.Value.PSObject.Properties['capabilities']
    if ($null -eq $c) { return ,@() }
    $cp = $c.Value.PSObject.Properties['properties']
    if ($null -eq $cp) { return ,@() }
    foreach ($x in $cp.Value.PSObject.Properties) { $names.Add($x.Name) }
    return ,$names.ToArray()
}

function Get-CapabilityStatus {
    # Safe lookup: returns 'missing' when absent, null, or malformed.
    param($Capabilities, [string]$Name)
    if ($null -eq $Capabilities) { return 'missing' }
    $p = Get-ExactProperty -Object $Capabilities -Name $Name
    if ($null -eq $p -or $null -eq $p.Value) { return 'missing' }
    $s = Get-ExactProperty -Object $p.Value -Name 'status'
    if ($null -eq $s -or $null -eq $s.Value) { return 'missing' }
    return [string]$s.Value
}

function Test-DeviceCapabilitySemantics {
    # Cross-field checks that JSON Schema alone does not express.
    # Only called after the structure has passed schema validation.
    param($Report, $Schema, $ErrorList, $WarningList)

    # Real calendar date check (the schema pattern alone accepts month 13).
    $dt = [datetime]::MinValue
    $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal
    $ok = [datetime]::TryParse([string]$Report.generatedAtUtc, [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$dt)
    if (-not $ok) {
        $ErrorList.Add(("`$.generatedAtUtc: value '{0}' looks like a timestamp but is not a real date/time." -f $Report.generatedAtUtc))
    }

    $caps = $Report.capabilities
    $camera = Get-CapabilityStatus -Capabilities $caps -Name 'rearCamera'
    $depth  = Get-CapabilityStatus -Capabilities $caps -Name 'depthSensor'
    $level  = [string]$Report.overallSupportLevel

    if ($level -eq 'full-depth') {
        if ($camera -ne 'supported' -or $depth -ne 'supported') {
            $ErrorList.Add(("`$.overallSupportLevel: 'full-depth' requires rearCamera and depthSensor to both be 'supported', but rearCamera is '{0}' and depthSensor is '{1}'." -f $camera, $depth))
        }
    }
    if ($level -eq 'camera-only') {
        if ($camera -ne 'supported' -or $depth -ne 'unsupported') {
            $ErrorList.Add(("`$.overallSupportLevel: 'camera-only' requires rearCamera 'supported' and depthSensor 'unsupported', but rearCamera is '{0}' and depthSensor is '{1}'." -f $camera, $depth))
        }
    }

    # Missing / unknown values are not errors; they are reported as warnings.
    foreach ($name in (Get-KnownCapabilityNames -Schema $Schema)) {
        $s = Get-CapabilityStatus -Capabilities $caps -Name $name
        if ($s -eq 'missing') {
            $WarningList.Add(("capability '{0}' is not reported; it will be treated as 'unknown'." -f $name))
        } elseif ($s -eq 'unknown') {
            $WarningList.Add(("capability '{0}' has status 'unknown'." -f $name))
        }
    }
}

function Test-DeviceCapabilityReportFile {
    # Validates one report file. Never throws for bad input; returns a result:
    #   File, IsValid, Errors (string[]), Warnings (string[])
    param([string]$ReportPath, $Schema)

    $errs  = New-Object 'System.Collections.Generic.List[string]'
    $warns = New-Object 'System.Collections.Generic.List[string]'
    $data  = $null

    if (-not (Test-Path -LiteralPath $ReportPath -PathType Leaf)) {
        $errs.Add("File not found: $ReportPath")
    } else {
        $text = $null
        try {
            $full = Convert-Path -LiteralPath $ReportPath
            $text = [System.IO.File]::ReadAllText($full)
        } catch {
            $errs.Add("Could not read file: $($_.Exception.Message)")
        }
        if ($errs.Count -eq 0) {
            if ([string]::IsNullOrWhiteSpace($text)) {
                $errs.Add('File is empty.')
            } else {
                try {
                    $data = ConvertFrom-Json -InputObject $text
                } catch {
                    $errs.Add("File is not valid JSON (it may be truncated or have a typo): $($_.Exception.Message)")
                }
                if ($errs.Count -eq 0 -and $null -eq $data) {
                    $errs.Add("`$: the file contains JSON null; a report object was expected.")
                }
            }
        }
    }

    if ($errs.Count -eq 0) {
        Test-SchemaNode -Value $data -Schema $Schema -Root $Schema -Path '$' -ErrorList $errs
    }
    if ($errs.Count -eq 0) {
        Test-DeviceCapabilitySemantics -Report $data -Schema $Schema -ErrorList $errs -WarningList $warns
    }

    return [pscustomobject]@{
        File     = $ReportPath
        IsValid  = ($errs.Count -eq 0)
        Errors   = $errs.ToArray()
        Warnings = $warns.ToArray()
    }
}
