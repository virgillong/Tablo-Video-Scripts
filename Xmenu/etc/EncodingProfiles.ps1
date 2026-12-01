
# ============================================================
# Encoding Profile Editor
# Requires an existing $profiles hashtable
# ============================================================

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# Default path fallback for rootDir
if (-not $env:rootDir) {
    $env:rootDir = (Resolve-Path "$PSScriptRoot\..").Path
}
$rootDir = $env:rootDir 


Import-Module (Join-Path $rootDir "etc\includes\UIHelpers.psm1") -Force
Import-Module (Join-Path $rootDir "etc\includes\alert.psm1") -Force
Import-Module (Join-Path $rootDir "etc\includes\settings.psm1") -Force
Import-Module (Join-Path $rootDir "etc\includes\addinputrow.psm1") -Force



# ------------------------------------------------------------------------
# ConvertTo-Hashtable 
# =========================================================================
function ConvertTo-Hashtable {
    param($Object)

    if ($null -eq $Object) {
        return $null
    }

    if ($Object -is [System.Management.Automation.PSCustomObject]) {

        $hash = @{}

        foreach ($property in $Object.PSObject.Properties) {
            $hash[$property.Name] = ConvertTo-Hashtable $property.Value
        }

        return $hash
    }

    if ($Object -is [array]) {
        return ,@($Object | ForEach-Object {
            ConvertTo-Hashtable $_
        })
    }

    return $Object
}


# ------------------------------------------------------------
# Load selected profile into the textboxes
# ------------------------------------------------------------

function Load-Profile {
    param ($State, [string]$Name)

    if (-not $State.Profiles.ContainsKey($Name)) {
        return
    }

    $p = $State.Profiles[$Name]
    $c = $State.Controls

    $c.VideoFFmpeg.Text  = $p.Video.FFmpeg
    $c.VideoHB.Text      = $p.Video.HandBrake
    $c.VideoQuality.Text = [string]$p.Video.Quality

    $c.AudioFFmpeg.Text  = $p.Audio.FFmpeg
    $c.AudioHB.Text      = $p.Audio.HandBrake
    $c.AudioBitrate.Text = [string]$p.Audio.Bitrate
}

# ------------------------------------------------------------
# Update hashtable from textboxes
# ------------------------------------------------------------

function Update-Profile {
    param ($State, [string]$Name)

    $c = $State.Controls

    # Validate numeric fields

    $quality = 0
    $bitrate = 0

    if (-not [int]::TryParse($c.VideoQuality.Text, [ref]$quality)) {
        [System.Windows.Forms.MessageBox]::Show(
            "Video Quality must be a valid integer.",
            "Invalid Quality"
        )
        return $false
    }

    if (-not [int]::TryParse($c.AudioBitrate.Text, [ref]$bitrate) -or $bitrate -le 0) {
        [System.Windows.Forms.MessageBox]::Show(
            "Audio Bitrate must be a positive integer.",
            "Invalid Bitrate"
        )
        return $false
    }

    # Validate encoder fields

    foreach ($field in @(
        $c.VideoFFmpeg,
        $c.VideoHB,
        $c.AudioFFmpeg,
        $c.AudioHB
    )) {
        if ([string]::IsNullOrWhiteSpace($field.Text)) {
            [System.Windows.Forms.MessageBox]::Show(
                "Encoder fields cannot be empty.",
                "Invalid Setting"
            )
            return $false
        }
    }

    # Update existing hashtable

    $p = $State.Profiles[$Name]

    $p.Video.FFmpeg    = $c.VideoFFmpeg.Text.Trim()
    $p.Video.HandBrake = $c.VideoHB.Text.Trim()
    $p.Video.Quality   = $quality

    $p.Audio.FFmpeg    = $c.AudioFFmpeg.Text.Trim()
    $p.Audio.HandBrake = $c.AudioHB.Text.Trim()
    $p.Audio.Bitrate   = $bitrate

    return $true
}
# ------------------------------------------------------------
# ------------------------------------------------------------

# JSON file location
$profilesFile = "D:\Desktop\Tablo\Xmenu\data\encodingProfiles.json"

$themeFile = Join-Path $rootDir "data\theme.txt"
$currentMode = Import-ThemeState -themeFile $themeFile


# Load JSON
$json = Get-Content -Path $profilesFile -Raw

if ([string]::IsNullOrWhiteSpace($json)) {
    Write-Host "ERROR: JSON file is empty!" -ForegroundColor Red
    return
}

# Convert JSON to PowerShell object
$jsonObject = $json | ConvertFrom-Json

# Convert to hashtable
$profiles = ConvertTo-Hashtable $jsonObject



# ------------------------------------------------------------
# Verify profiles
# ------------------------------------------------------------

if ($null -eq $profiles -or $profiles.Count -eq 0) {
    [System.Windows.Forms.MessageBox]::Show(
        "No encoding profiles were loaded.",
        "Profile Editor",
        "OK",
        "Error"
    )
    return
}

# ------------------------------------------------------------
# Create form
# ------------------------------------------------------------

$form = New-Object System.Windows.Forms.Form
$form.Text = "Encoding Profile Editor"
$form.Font = $global:FontRegular
$form.Size = New-Object System.Drawing.Size(620, 600)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false
Set-FormTheme -Form $form -Mode $currentMode

# ------------------------------------------------------------
# Profile selection
# ------------------------------------------------------------
$topStrt = 40
$spacing = 50
$top = $topstrt
$topstrtgrp = 40

$comboProfile, $labelProfile = Add-InputRow $form "Encoding Profile:"   $top "combobox"
foreach ($name in $profiles.Keys) {
    [void]$comboProfile.Items.Add($name)
}

$form.Controls.Add($comboProfile)

# ------------------------------------------------------------
# Video group
# ------------------------------------------------------------

$groupVideo = New-Object System.Windows.Forms.GroupBox
$groupVideo.Text = "Video Settings"
$groupVideo.Location = New-Object System.Drawing.Point(25, 70)
$groupVideo.Size = New-Object System.Drawing.Size(550, 145)
Set-GroupBoxStyle -GroupBox $groupVideo -Mode $currentMode
$form.Controls.Add($groupVideo)

# ------------------------------------------------------------
# Audio group
# ------------------------------------------------------------

$groupAudio = New-Object System.Windows.Forms.GroupBox
$groupAudio.Text = "Audio Settings"
$groupAudio.Location = New-Object System.Drawing.Point(25, 225)
$groupAudio.Size = New-Object System.Drawing.Size(550, 145)
Set-GroupBoxStyle -GroupBox $groupAudio -Mode $currentMode
$form.Controls.Add($groupAudio)

# ------------------------------------------------------------
# Video fields
# ------------------------------------------------------------

$txtVideoFFmpeg, $label = Add-InputRow $form "FFmpeg:"    30 "combobox"
$txtVideoFFmpeg.Items.AddRange(@("libx264", "libx265", "libsvtav1"))
$groupVideo.Controls.Add($label)
$groupVideo.Controls.Add($txtVideoFFmpeg)

$txtVideoHB, $label = Add-InputRow $form "HandBrake:"    65 "combobox"
$txtVideoHB.Items.AddRange(@("x264", "x265", "svt_av1"))
$groupVideo.Controls.Add($label)
$groupVideo.Controls.Add($txtVideoHB)

$txtVideoQuality, $label = Add-InputRow $form "Quality:"    100 "combobox"
# Add  values 15-30
foreach ($quality in 15..30) {
   $txtVideoQuality.Items.Add($quality.ToString()) | Out-Null
}
# Set default selection
# xtVideoQuality.SelectedItem = $DefaultVideoQuality.ToString()

$groupVideo.Controls.Add($label)
$groupVideo.Controls.Add($txtVideoQuality)

# ------------------------------------------------------------
# Audio fields
# ------------------------------------------------------------

$txtAudioFFmpeg, $label = Add-InputRow $form "FFmpeg:"    30 "combobox"
$txtAudioFFmpeg.Items.AddRange(@("aac", "libmp3lame", "ac3", "eac3", "libopus"))
$groupAudio.Controls.Add($label)
$groupAudio.Controls.Add($txtAudioFFmpeg)

$txtAudioHB, $label = Add-InputRow $form "HandBrake:"    65 "combobox"
$txtAudioHB.Items.AddRange(@("av_aac", "mp3", "ac3", "eac3", "opus"))
$groupAudio.Controls.Add($label)
$groupAudio.Controls.Add($txtAudioHB)

$txtAudioBitrate, $label = Add-InputRow $form  "Bitrate:"    100 "textbox"
$groupAudio.Controls.Add($label)
$groupAudio.Controls.Add($txtAudioBitrate)



# ------------------------------------------------------------
# Store references in form Tag
# ------------------------------------------------------------

$form.Tag = @{
    Profiles = $profiles
    ProfileFile = $profilesFile
    Controls = @{
        VideoFFmpeg = $txtVideoFFmpeg
        VideoHB = $txtVideoHB
        VideoQuality = $txtVideoQuality
        AudioFFmpeg = $txtAudioFFmpeg
        AudioHB = $txtAudioHB
        AudioBitrate = $txtAudioBitrate
    }
}


# ------------------------------------------------------------
# Profile selection event
# ------------------------------------------------------------

$comboProfile.Add_SelectedIndexChanged({

    $state = $this.FindForm().Tag

    Load-Profile -State $state -Name $this.SelectedItem
})

# ------------------------------------------------------------
# Update Profile button
# ------------------------------------------------------------

# $btnUpdate, $null = Add-InputRow $form ""   395 "button"
# $btnUpdate.Text = "Update Profile"
# $btnUpdate.Left = 25
# $btnUpdate.Height = $buttonHght
# $btnUpdate.Width = $buttonwidth
# $form.Controls.Add($btnUpdate)

# $btnUpdate.Add_Click({
#   $formRef = $this.FindForm()
#    $state = $formRef.Tag
#    $name = $comboProfile.SelectedItem
#    if ($null -eq $name) {
#       return
#    }
#    if (Update-Profile -State $state -Name $name) {
#        $lblStatus.Text = "Profile updated in memory: $name"
#   }
# })

# ------------------------------------------------------------
# Save JSON button
# ------------------------------------------------------------
$btnSave, $null = Add-InputRow $form ""   395 "button"
$btnSave.Text = "Save Profile"
$btnSave.Left = 25
$btnSave.Height = $buttonHght
$btnSave.Width = $buttonwidth
$form.Controls.Add($btnSave)

$btnSave.Add_Click({

    $formRef = $this.FindForm()
    $state = $formRef.Tag
    $name = $comboProfile.SelectedItem

    if ($null -eq $name) {
        return
    }

    # First update the hashtable

    if (-not (Update-Profile -State $state -Name $name)) {
        return
    }

    try {
        $json = $state.Profiles |
            ConvertTo-Json -Depth 10

        Set-Content -Path $state.ProfileFile `
                    -Value $json `
                    -Encoding UTF8

        $lblStatus.Text = "Saved successfully: $name"
	Show-Alert -Title "Invalid Video Directory" -Message "Encoding profiles saved successfully."
    }
    catch {
        [System.Windows.Forms.MessageBox]::Show(
            "Failed to save profiles:`r`n$_",
            "Save Error",
            "OK",
            "Error"
        )
    }
})


# ------------------------------------------------------------
# Default Factory button
# ------------------------------------------------------------
$btnFactory, $null = Add-InputRow $form "" 395 "button"
$btnFactory.Text = "Factory Defaults"
$btnFactory.Left = 220
$btnFactory.Height = $buttonHght
$btnFactory.Width = 155
$form.Controls.Add($btnFactory)

$btnFactory.Add_Click({

    $state = $this.FindForm().Tag

    $factoryFile = Join-Path $rootDir "data\encodingProfiles.factory.json"

    if (-not (Test-Path $factoryFile)) {
        Show-Alert -Title "Factory Defaults" `
                   -Message "Factory profile file not found."
        return
    }
    
    $result = Show-Alert `
        -Message "This will replace ALL current encoding profiles with factory defaults.`r`n`r`nContinue?" `
        -Buttons YesNo `
        -Title "Confirm Replace with Defaults"
    
   
    if ($result -ne "Yes") {
        return
    }

    try {

        # Read factory JSON
        $json = Get-Content -Path $factoryFile -Raw

        # Validate JSON
        $jsonObject = $json | ConvertFrom-Json -ErrorAction Stop

        # Convert to hashtable
        $profiles = ConvertTo-Hashtable $jsonObject

        if ($null -eq $profiles -or $profiles.Count -eq 0) {
            throw "Factory profile file is empty."
        }

        # Replace current JSON file
        Copy-Item -Path $factoryFile `
                  -Destination $state.ProfileFile `
                  -Force

        # Update form state
        $state.Profiles = $profiles

        # Reload profile dropdown
        $comboProfile.Items.Clear()

        foreach ($name in $profiles.Keys) {
            [void]$comboProfile.Items.Add($name)
        }

        # Select first profile
        if ($comboProfile.Items.Count -gt 0) {
            $comboProfile.SelectedIndex = 0
        }

        $lblStatus.Text = "Factory defaults restored."

        Show-Alert -Title "Factory Defaults" `
                   -Message "Factory encoding profiles successfully restored."

    }
    catch {

        [System.Windows.Forms.MessageBox]::Show(
            "Failed to restore factory defaults:`r`n$_",
            "Restore Error",
            "OK",
            "Error"
        )
    }
})

# ------------------------------------------------------------
# Close button
# ------------------------------------------------------------
$btnClose, $null = Add-InputRow $form ""   395 "button"
$btnClose.Text = "Close"
$btnClose.Location = New-Object System.Drawing.Point(445, 395)
$btnClose.Height = $buttonHght
$btnSave.Width = $buttonwidth

# $btnClose.Size = New-Object System.Drawing.Size(130, 35)
$form.Controls.Add($btnClose)

$btnClose.Add_Click({
    $this.FindForm().Close()
})

# ------------------------------------------------------------
# Status label
# ------------------------------------------------------------
$null, $label = Add-InputRow $form  "_______________________________________________"   430 ""
$label.Left = 50


$null, $lblStatus = Add-InputRow $form  "Select a profile to view its settings."   470 ""
# $lblStatus = New-Object System.Windows.Forms.Label
# $lblStatus.Text = "Select a profile to view its settings."
$lblStatus.Left = 50
$lblStatus.Size = New-Object System.Drawing.Size(550, 25)
$lblStatus.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
# $lblStatus.BackColor = "Gray"
$form.Controls.Add($lblStatus)

# ------------------------------------------------------------
# Display form
# ------------------------------------------------------------

if ($comboProfile.Items.Count -gt 0) {
    $comboProfile.SelectedIndex = 0
}

[void]$form.ShowDialog()
