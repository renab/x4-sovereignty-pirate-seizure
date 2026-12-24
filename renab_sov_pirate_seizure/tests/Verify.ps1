param([string]$Game = 'D:\SteamLibrary\steamapps\common\X4 Foundations')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path ([IO.Path]::GetTempPath()) ('renab-pirate-' + [guid]::NewGuid())
$null = New-Item -ItemType Directory -Path $work
function Assert($condition, [string]$message) { if (-not $condition) { throw $message } }
function Extract-Catalog($folder, $label, $pattern) {
    foreach ($cat in Get-ChildItem -LiteralPath $folder -Filter '*.cat' | Where-Object Name -Match '^(ext_|subst_)?\d+\.cat$' | Sort-Object Name) {
        $data = [IO.File]::OpenRead([IO.Path]::ChangeExtension($cat.FullName, '.dat'))
        try {
            [long]$offset = 0
            foreach ($row in [IO.File]::ReadLines($cat.FullName)) {
                Assert ($row -match '^(.+) (\d+) \d+ (\S+)$') "Unexpected catalog row: $row"
                $path = $Matches[1]; $size = [int]$Matches[2]; $hash = $Matches[3]
                if ($path -match $pattern) {
                    $bytes = [byte[]]::new($size)
                    $data.Position = $offset
                    $data.ReadExactly($bytes, 0, $size)
                    Assert ([Convert]::ToHexString([Security.Cryptography.MD5]::HashData($bytes)) -eq $hash) "Catalog checksum failed: $path"
                    $dest = Join-Path $work "$label/$path"
                    $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
                    [IO.File]::WriteAllBytes($dest, $bytes)
                }
                $offset += $size
            }
        } finally { $data.Dispose() }
    }
}
function Load-Xml($path) {
    $doc = [xml]::new()
    $reader = [Xml.XmlReader]::Create($path)
    try { $doc.Load($reader) } finally { $reader.Dispose() }
    return ,$doc
}
function Apply-Diff($doc, $diff) {
    $undo = [System.Collections.Generic.List[object]]::new()
    foreach ($op in $diff.DocumentElement.SelectNodes('*')) {
        $nodes = $doc.SelectNodes($op.sel)
        Assert ($nodes.Count -eq 1) "Selector matched $($nodes.Count), expected exactly 1: $($op.sel)"
        $n = $nodes[0]
        if ($op.Name -eq 'replace') {
            Assert ($n.NodeType -eq 'Attribute') 'Only attribute replacement supported'
            $undo.Add(@{kind='replace'; node=$n; old=$n.Value})
            $n.Value = $op.InnerText.Trim()
        } elseif ($op.Name -eq 'add') {
            Assert ($op.pos -eq 'after' -and $n.NodeType -eq 'Element') 'Unexpected insertion'
            foreach ($element in $op.SelectNodes('*')) {
                $n = $n.ParentNode.InsertAfter($doc.ImportNode($element,$true),$n)
                $undo.Add(@{kind='add'; node=$n})
            }
        } else { throw "Unsupported operation $($op.Name)" }
        Write-Host "PASS exact selector: $($op.sel)"
    }
    return ,$undo
}
function Validate($doc, $schemaPath) {
    $set = [Xml.Schema.XmlSchemaSet]::new()
    $set.XmlResolver = [Xml.XmlUrlResolver]::new()
    $null = $set.Add($null,$schemaPath)
    $set.Compile()
    $doc.Schemas = $set
    $doc.Validate($null)
}
function Verify-Rest($doc, $undo, $original) {
    for ($i=$undo.Count-1; $i -ge 0; $i--) {
        $entry=$undo[$i]
        if ($entry.kind -eq 'replace') { $entry.node.Value=$entry.old }
        else { $null=$entry.node.ParentNode.RemoveChild($entry.node) }
    }
    Assert ($doc.OuterXml -ceq $original) 'Unrelated upstream XML changed'
}
try {
    $sov = Join-Path $Game 'extensions/sector_sovereignty'
    $swi = Join-Path $Game 'extensions/starwarsmod_m1'
    Assert ((Get-Content "$Game/version.dat" -First 1) -eq '800') 'Expected X4 8.00'
    # Read only the manifest opening tag; the upstream localized description contains control characters.
    Assert ((Get-Content "$sov/content.xml" -Raw) -match 'id="ws_3693730355".*?version="111"') 'Expected Sector Sovereignty 1.11'
    Assert ((Get-Content "$swi/content.xml" -Raw) -match 'id="SW Interworlds".*?version="091"') 'Expected SWI 0.91'
    $manifest = Load-Xml "$root/content.xml"
    Assert ($manifest.content.id -eq 'renab_sov_pirate_seizure' -and $manifest.content.version -eq '010' -and $manifest.content.save -eq 'false') 'Manifest mismatch'
    foreach ($id in 'ws_3693730355','SW Interworlds') {
        Assert ($manifest.SelectNodes("/content/dependency[@id='$id'][@optional='false']").Count -eq 1) "Missing dependency $id"
    }
    Extract-Catalog $Game base '^(md|aiscripts|libraries)/.*\.xsd$'
    Extract-Catalog $sov sov '^(md/seize_station|aiscripts/order\.seize\.station)\.xml$'
    Extract-Catalog $swi swi '^libraries/factions\.xml$'
    $sw = Load-Xml "$work/swi/libraries/factions.xml"
    Assert ($sw.SelectNodes("//faction[@id='valarian']/relations[@locked='1']/relation[@faction='player'][@relation='-0.01']").Count -eq 1) 'PIR lock changed'
    Assert ($sw.SelectNodes("//faction[@id='blacksun']/relations[not(@locked='1')]").Count -eq 1) 'Black Sun diplomacy changed'
    Assert ($sw.SelectNodes("//faction[@id='hapes']").Count -eq 1) 'Hapan faction missing'
    Write-Host 'PASS installed versions, SWI faction definitions and catalog hashes'
    $md = Load-Xml "$work/sov/md/seize_station.xml"
    $ai = Load-Xml "$work/sov/aiscripts/order.seize.station.xml"
    $mdOriginal=$md.OuterXml; $aiOriginal=$ai.OuterXml
    $mdDiff = Load-Xml "$root/extensions/sector_sovereignty/md/seize_station.xml"
    $aiDiff = Load-Xml "$root/extensions/sector_sovereignty/aiscripts/order.seize.station.xml"
    Assert ($mdDiff.SelectNodes('/diff/*').Count -eq 2 -and $aiDiff.SelectNodes('/diff/*').Count -eq 2) 'Unexpected patch size'
    # Original script demonstrates X4's list literal, indexof, faction object comparison, and zero sentinel.
    Assert ($md.SelectNodes('//do_if[contains(@value,".indexof.") and contains(@value,"== 0")]').Count -gt 0) 'Native indexof syntax missing'
    $mdUndo=Apply-Diff $md $mdDiff
    $aiUndo=Apply-Diff $ai $aiDiff
    Validate $md "$work/base/md/md.xsd"
    Validate $ai "$work/base/aiscripts/aiscripts.xsd"
    Write-Host 'PASS patched MD and AI validate against installed X4 schemas'
    $target=$md.SelectSingleNode('//do_if[@value="$ownerRelation ge Settings.$hostileThreshold and $renabPirateTargets.indexof.{$station.owner} == 0"]')
    Assert ($null -ne $target -and $target.SelectSingleNode('set_value[@name="$reason"]').exact -eq "'Station is not hostile'") 'Target check mismatch'
    $allow=$md.SelectSingleNode('//set_value[@name="$renabPirateTargets"]').exact
    Assert ($allow -ceq '[faction.valarian]') 'Default allowlist changed'
    Assert ($md.SelectNodes('//set_value[@name="Settings.$hostileThreshold"][@exact="-0.01"]').Count -eq 1) 'Threshold changed'
    Assert ($md.SelectNodes('//do_if[@value="$fRel ge Settings.$hostileThreshold"]/append_to_list[@name="$eligibleFactions"]').Count -eq 1) 'Recipient filter changed'
    Assert ($md.SelectNodes('//cue[@name="OnInteractMenuReady"][@instantiate="true"]/conditions/event_cue_signalled').Count -eq 1) 'Menu cue is not instantiated on demand'
    Assert ($md.SelectNodes('//cue[@name="InitSettingsOnLoad"]/conditions/event_game_loaded').Count -eq 1) 'Original settings reload missing'
    # The actual target expression and actual following guard ordering are checked above/below.
    $expectedGuards=@('@$station.isfactionheadquarters','$station.isshipyard','$station.iswharf','$station.sector.owner != faction.player')
    $next=$target.NextSibling
    foreach ($guard in $expectedGuards) {
        while ($next.NodeType -ne 'Element') { $next=$next.NextSibling }
        Assert ($next.Name -eq 'do_elseif' -and $next.value -ceq $guard) "Eligibility guard changed: $guard"
        $next=$next.NextSibling
    }
    Assert ($md.SelectNodes('//set_value[@name="$canProceed"][@exact="$totalMarines ge $requiredMarines"]').Count -eq 1) 'Marine gate changed'
    Assert ($ai.SelectNodes('//set_faction_relation[@faction="$recipient"][@otherfaction="faction.player"][@value="$recipient.relationto.{faction.player} + $actualGain"]').Count -eq 1) 'Recipient reward changed'
    Assert ($ai.SelectNodes('//do_if[@value="@$originalowner.exists and $originalowner != faction.valarian"]/set_faction_relation[@faction="$originalowner"]').Count -eq 1) 'Owner penalty guard changed'
    Assert ($ai.SelectNodes('//do_elseif[@value="@$originalowner.exists and $originalowner == faction.valarian"]/set_value[@name="$reportText"]').Count -eq 1) 'Locked-owner report missing'
    Assert ($ai.SelectNodes('//set_faction_relation').Count -eq 2) 'Unexpected diplomatic action'
    Assert ($ai.SelectNodes('//set_owner[@object="$station"][@faction="$recipient"]').Count -eq 1) 'Native ownership transfer changed'
    # Offline behavioral model of the verified menu predicates; not the X4 expression engine.
    function Eligibility($owner,$rel,$sector,$kind,$capital,$enabled,$recipients,$list) {
        if (-not $enabled -or -not $capital) { return 'no menu' }
        if ($rel -ge -0.01 -and $owner -notin $list) { return 'not hostile' }
        if ($kind -eq 'HQ') { return 'HQ' }
        if ($kind -eq 'shipyard') { return 'shipyard' }
        if ($kind -eq 'wharf') { return 'wharf' }
        if (-not $sector) { return 'foreign' }
        if (-not $recipients) { return 'no recipients' }
        return 'eligible'
    }
    $list=@('valarian')
    $cases=@(
        @('PIR factory','valarian',-0.01,$true,'factory',$true,$true,$true,'eligible'),
        @('foreign sector','valarian',-0.01,$false,'factory',$true,$true,$true,'foreign'),
        @('HQ','valarian',-0.01,$true,'HQ',$true,$true,$true,'HQ'),
        @('shipyard','valarian',-0.01,$true,'shipyard',$true,$true,$true,'shipyard'),
        @('wharf','valarian',-0.01,$true,'wharf',$true,$true,$true,'wharf'),
        @('Black Sun default','blacksun',-0.0032,$true,'factory',$true,$true,$true,'not hostile'),
        @('Black Sun hostile','blacksun',-0.1,$true,'factory',$true,$true,$true,'eligible'),
        @('neutral conventional','other',-0.01,$true,'factory',$true,$true,$true,'not hostile'),
        @('hostile conventional','other',-0.1,$true,'factory',$true,$true,$true,'eligible'),
        @('friendly Hapes','hapes',0.1,$true,'factory',$true,$true,$true,'not hostile'),
        @('player station','player',1.0,$true,'factory',$true,$true,$true,'not hostile'),
        @('non-capital','valarian',-0.01,$true,'factory',$false,$true,$true,'no menu'),
        @('disabled setting','valarian',-0.01,$true,'factory',$true,$false,$true,'no menu'),
        @('no eligible recipient','valarian',-0.01,$true,'factory',$true,$true,$false,'no recipients')
    )
    foreach ($c in $cases) {
        $actual=Eligibility $c[1] $c[2] $c[3] $c[4] $c[5] $c[6] $c[7] $list
        Assert ($actual -eq $c[8]) "Model failed: $($c[0]): $actual"
        Write-Host "PASS modeled: $($c[0])"
    }
    Assert ((Eligibility blacksun -0.0032 $true factory $true $true $true @('valarian','blacksun')) -eq 'eligible') 'Opt-in model failed'
    Assert ((Eligibility valarian -0.01 $true factory $true $true $true @()) -eq 'not hostile') 'Disabled model failed'
    Verify-Rest $md $mdUndo $mdOriginal
    Verify-Rest $ai $aiUndo $aiOriginal
    Write-Host 'PASS opt-in and disabled models; all unrelated upstream XML is identical'
    Write-Host 'OFFLINE PASS. X4 runtime and game UI not exercised.'
} finally {
    # Remove only our freshly created, verified temporary directory.
    $tempFull=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\','/')
    $full=[IO.Path]::GetFullPath($work)
    if ([IO.Path]::GetDirectoryName($full) -eq $tempFull -and [IO.Path]::GetFileName($full) -like 'renab-pirate-*') {
        Remove-Item -LiteralPath $full -Recurse -Force
    }
}
