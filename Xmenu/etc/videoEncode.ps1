Add-Type -AssemblyName 'System.Windows.Forms'
Add-Type -AssemblyName 'System.Drawing'
Import-Module Microsoft.PowerShell.ThreadJob

$debug = "True"
$debugVerbose = "True"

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
# Convert-ToBytes
# Converts user input like 400MB or 2GB into bytes
# =========================================================================
function Convert-ToBytes($sizeStr) {
    if ($sizeStr -match '^\d+$') {
        return [int64]$sizeStr
    } elseif ($sizeStr -match '^(\d+)(MB|GB)$') {
        $value = [int]$matches[1]
        switch ($matches[2]) {
            'MB' { return $value * 1MB }
            'GB' { return $value * 1GB }
        }
    } else {
	Show-Alert -Message "Invalid size format. Use numeric bytes or format like 400MB."
        
    }
}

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

# ------------------------------------------------------------------------
#  Update-EncoderPresets
# ========================================================================

function Update-EncoderPresets {

    # Get selected profile and encoder application
    $profileName = [string]$comboProfile.SelectedItem
    $encoderType = [string]$comboBoxUsing.SelectedItem

    if ([string]::IsNullOrWhiteSpace($profileName)) { return }
    if ([string]::IsNullOrWhiteSpace($encoderType)) { return }

    # Get video settings
    $videoSettings = $profiles[$profileName].Video

    if ($null -eq $videoSettings) { return }

    # Get encoder name directly from JSON
    $encoder = [string]$videoSettings[$encoderType]

    # Get saved quality
    $savedPreset = [string]$DefaultPresetValue

    # Write-Host "--------------------------------"
    # Write-Host "Profile: $profileName"
    # Write-Host "Application: $encoderType"
    # Write-Host "Encoder: $encoder"

    # Choose preset collection
    switch -Wildcard ($Encoder) {
        "*svtav1*" {
	    $presetList = $av1Presets
	    # Write-Host "Preset collection: AV1"
	}

        "*nvenc*" {
	    $presetList = $nvencPresets
	    # Write-Host "Preset collection: nvenc"
        }

        default {
	    $presetList = $presets
	    # Write-Host "Preset collection: x264/x265"
	}
    }

    # Clear ComboBox
    $comboBoxPreset.Items.Clear()

    # Populate preset options
    foreach ($presetName in $presetList.Keys) {
        [void]$comboBoxPreset.Items.Add($presetName)
    }

    # Find matching preset
    $matchingPreset = $presetList.GetEnumerator() |
        Where-Object { $_.Value -eq $savedPreset } |
        Select-Object -First 1

    if ($null -ne $matchingPreset) {
        $comboBoxPreset.SelectedItem = $matchingPreset.Key
    }
    elseif ($encoder -match 'svt.?av1') {
        $comboBoxPreset.SelectedItem = "Balanced"
    }
    elseif ($encoder -match 'nvenc') {
	$comboBoxPreset.SelectedItem = "Medium"
    }
    else {
        $comboBoxPreset.SelectedItem = "Medium (Default)"
    }

    # Write-Host "Selected preset: $($comboBoxPreset.SelectedItem)"
}

# ------------------------------------------------------------------------
# display encoding parameters
# ========================================================================

function DisplayEncoding{
    param($profiles)

    Write-Host "`n========== Encoding Profiles ==========" -ForegroundColor Cyan
    foreach ($profileName in $profiles.Keys) {
	$profile = $profiles[$profileName]
     Write-Host "`n$profileName" -ForegroundColor Yellow
	Write-Host ("  Video:    FFmpeg={0,-12} HandBrake={1,-12} Quality={2}" -f `
	    $profile.Video.FFmpeg,
	    $profile.Video.HandBrake,
	    $profile.Video.Quality)
	Write-Host ("  Audio:    FFmpeg={0,-12} HandBrake={1,-12} Bitrate={2}k" -f `
	    $profile.Audio.FFmpeg,
	    $profile.Audio.HandBrake,
	    $profile.Audio.Bitrate)
    }
    Write-Host "`n======================================`n" -ForegroundColor Cyan

}
# ------------------------------------------------------------------------
# ------------------------------------------------------------------------



# Set file locations
$themeFile = Join-Path $rootDir "data\theme.txt"
$profilesFile = Join-Path $rootDir "data\encodingProfiles.json"

$currentMode = Import-ThemeState -themeFile $themeFile

$settings = Import-Settings

if ($settings) {
    $global:MCEBuddyCLI	    = $settings.MCEBuddyCLI        
    $global:HandBrakeCLI    = $settings.HandBrakeCLI       
    $global:FFmpegPath	    = $settings.FFmpegPath             
    $DefaultVideoDir	    = $settings.VideoDir
    $global:tempMp4Dir	    = $settings.TempMp4Dir
    $DefaultDest            = $settings.Destination
    $DefaultVideoQuality    = $settings.VideoQuality
    $DefaultProfileName	    = $settings.ProfileName
    $DefaultRunMode         = $settings.RunMode
    $DefaultMaxJobs         = $settings.MaxJobs
    $DefaultSize            = $settings.MinSize
    $DefaultAudioName	    = $settings.AudioOverride
    $DefaultPresetValue	    = $settings.Preset  
}

if ([string]::IsNullOrWhiteSpace($DefaultSize)) {
    $DefaultSize = "400MB"
    }   

if ([string]::IsNullOrWhiteSpace($DefaultVideoDir)) {
    $DefaultVideoDir = "D:\Desktop\Tablo\rec" 
}

# if ([string]::IsNullOrWhiteSpace($DefaultVideoQuality)) {
#	$DefaultVideoQuality = "23"
#    }   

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

 # DisplayEncoding  $profiles

# 1 = Mono
# 2 = Stereo
# 6 = 5.1
# 8 = 7.1

$audioOverride = @{
    "Stereo AAC" = @{
        FFmpeg = "aac"
        HandBrake = "av_aac"
        Channels = 2
        Bitrate = 128
    }
    
    "Surround Sound ac3" = @{
        FFmpeg = "ac3"
        HandBrake = "ac3"
        Bitrate = 448
    }

    "Stereo Opus" = @{
        FFmpeg = "libopus"
        HandBrake = "opus"
        Channels = 2
        Bitrate = 96
    }

    "None" = @{
    }
}


$presets = [ordered]@{
    "Ultrafast" = "ultrafast"
    "Super Fast" = "superfast"
    "Very Fast" = "veryfast"
    "Faster" = "faster"
    "Fast" = "fast"
    "Medium (Default)" = "medium"
    "Slow (Recommended)" = "slow"
    "Slower" = "slower"
    "Very Slow (Best Compression)" = "veryslow"
}

# SVT-AV1 presets
$av1Presets = [ordered]@{
    "Very Fast"       = "13"
    "Fast"            = "10"
    "Medium"          = "8"
    "Balanced"        = "6"
    "Slow"            = "4"
    "Very Slow"       = "2"
    "Slowest"         = "0"
}

# NVIDIA NVENC presets
$nvencPresets = [ordered]@{
    "Fast"       = "p1"
    "Faster"     = "p2"
    "Balanced"   = "p4"
    "Medium"     = "p5"
    "Slow"       = "p6"
    "Very Slow"  = "p7"
}

$formHght = 850
$formWidth = 1200
$listViewHght = 320

# --- Form ---
$form = New-Object System.Windows.Forms.Form
$form.Font = $global:FontRegular
$form.Text = "Re-encode mp4 → mp4"
$form.Size = New-Object System.Drawing.Size($formWidth,$formHght)
$form.StartPosition = "CenterScreen"
Set-FormTheme -Form $form -Mode $currentMode

$topStrt = 40
$spacing = 50
$top = $topstrt
$topstrtgrp = 40

# --- Folder selection ---
$textboxVideoDir, $labelVideoDir = Add-InputRow $form "Videos folder:"  $top "textbox"
$textboxVideoDir.text = $DefaultVideoDir

$browseVideoDir, $null = Add-InputRow $form ""   $top "browse"
$browseVideoDir.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $textboxVideoDir.Text = $dlg.SelectedPath
    }
})

$top = (1*$spacing) + $topstrt

# --- Destination folder ---
$textboxDest, $labelDest = Add-InputRow $form "Destination Folder:"   $top "textbox"
$textboxDest.ReadOnly = $true
$textboxDest.Text =  $DefaultDest

$browseDestButton, $null = Add-InputRow $form ""   $top "browse"
$browseDestButton.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $textboxDest.Text = $dlg.SelectedPath
    }
})

$top = (2*$spacing) + $topstrt

# Maximumconcurrent jobs Label & Textbox
$textboxMaxJobs , $labelMaxJobs  = Add-InputRow $form "Max Concurrent Jobs:"   $top "textbox"
$textboxMaxJobs.Text = $DefaultMaxJobs
$textboxMaxJobs.Width = 35
$textboxMaxJobs.Left = $global:labelLeft + $labelMaxJobs.Width

# Minimum Size Label & Textbox
$textboxMinSize , $labelMinSize  = Add-InputRow $form "Min Size (e.g., 400MB or 100000000):"   $top "textbox"
$labelMinSize.Left = $global:labelLeft + 290
$textboxMinSize.Left = $global:labelLeft2 + 240
$textboxMinSize.Width = 100
$textboxMinSize.Text = $DefaultSize


$top = (3*$spacing) + $topstrt


# ---------------------------------------------------------------
# --- Encoding Check Box ---
# ===============================================================

$CheckboxEnc, $label = Add-InputRow $form "" $top "checkbox"
$CheckboxEnc.text = "Encoding Parameters"

$CheckboxEnc.Appearance = [System.Windows.Forms.Appearance]::Button
# $CheckboxEnc.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$CheckboxEnc.FlatAppearance.BorderSize = 0
$CheckboxEnc.BackColor = [System.Drawing.ColorTranslator]::FromHtml("#444")
$CheckboxEnc.ForeColor = [System.Drawing.Color]::White
$CheckboxEnc.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter

$top = (4*$spacing) + $topstrt


# ---------------------------------------------------------------
#  FFmpeg encoding parameters group
# ===============================================================

$groupEnc = New-Object System.Windows.Forms.GroupBox
$groupEnc.Text = "Encoding Parameters"
$groupEnc.Location = New-Object Drawing.Point($labelleft,$top)
$groupEnc.Size = New-Object Drawing.Size(920,130)
Set-GroupBoxStyle -GroupBox $groupEnc -Mode $currentMode
$form.Controls.Add($groupEnc)


$topgrp = $topstrtgrp

# Video Profile
$comboProfile , $labelProfile  = Add-InputRow $form "Video Profile:"   $topgrp "combobox"
$labelProfile.Left = $global:labelLeft
$comboProfile.Left = $labelLeft + $labelProfile.Width 
$comboProfile.Size     = New-Object System.Drawing.Size(250, 30)
$comboProfile.Items.AddRange([string[]]$profiles.Keys)
$comboProfile.SelectedItem = $DefaultProfileName

# Video Quality Label & ComboBox
$comboVidQual, $labelVidQual = Add-InputRow $form "Video Quality override (CRF):" $topgrp "combobox"
$comboVidQual.Width = 60
$labelVidQual.Left = $global:labelLeft2 + 100
$comboVidQual.Left = $global:labelLeft2 + 100 + $labelVidQual.Width
# Add blank option and values 15-30
$comboVidQual.Items.Add(" ") | Out-Null
foreach ($quality in 15..30) {
    $comboVidQual.Items.Add($quality.ToString()) | Out-Null
}
# Set default selection
$comboVidQual.SelectedItem = $DefaultVideoQuality.ToString()

$topgrp = (1*$spacing) + $topstrtgrp

# Label encoder preset
$comboBoxPreset , $labelPreset  = Add-InputRow $form  "Encoder Preset:"   $topgrp "combobox"
$comboBoxPreset.Left = $global:labelLeft + $labelPreset.Width
$comboBoxPreset.Size = New-Object System.Drawing.Size(230,30)

# $comboBoxPreset.Items.AddRange([string[]]$presets.Keys)
# $comboBoxPreset.SelectedItem = $DefaultPresetValue


# Label audio override
$comboBoxAudio , $labelAudio  = Add-InputRow $form  "Audio Override:"   $topgrp "combobox"
$labelAudio.Left = $global:labelLeft2 + 100
$comboBoxAudio.Left = $global:labelLeft2 + $labelAudio.Width + 100
$comboBoxAudio.Size = New-Object System.Drawing.Size(250,30)
$comboBoxAudio.Items.AddRange([string[]]$audioOverride.Keys)
$comboBoxAudio.SelectedItem = $DefaultAudioName


$groupEnc.Controls.Add($comboVidQual)
$groupEnc.Controls.Add($labelVidQual)
$groupEnc.Controls.Add($comboProfile)
$groupEnc.Controls.Add($labelProfile)
$groupEnc.Controls.Add($comboBoxPreset)
$groupEnc.Controls.Add($labelPreset)
$groupEnc.Controls.Add($comboBoxAudio)
$groupEnc.Controls.Add($labelAudio)

 # $groupEnc.Visible = $false

$top = (8*$spacing) + $topstrt
#$top = (15*$spacing) + $topstrt

# --- Start button ---
$btnStart, $null = Add-InputRow $form ""   $top "button"
$btnStart.Text = "Start Processing"
$btnStart.Location = New-Object System.Drawing.Point($global:labelLeft, $top)
$btnStart.Width = $buttonwidth + 30

# Label Using
$comboBoxUsing, $labelUsing  = Add-InputRow $form  "Using Encoder:"  $top "combobox"
$labelUsing.Left = $global:labelLeft + $btnStart.Width + 100
$comboBoxUsing.Left = $global:labelLeft + $btnStart.Width + 100 + $labelUsing.Width
$comboBoxUsing.Size = New-Object System.Drawing.Size(150,30)
$comboBoxUsing.Items.AddRange(@("FFmpeg", "HandBrake"))
$comboBoxUsing.SelectedIndex = 0    # FFmpeg


# --- Cancel button ---
$btnCancel, $null = Add-InputRow $form ""   $top "button"
$btnCancel.Text = "Cancel Processing"
$btnCancel.Height = $buttonHght
$btnCancel.Width = $buttonwidth + 30
$btnCancel.Left = $global:labelLeft + 650
 $btnCancel.Enabled = $false

$top = (9*$spacing-10) + $topstrt

# --- ListView for job status ---
$listView = New-Object System.Windows.Forms.ListView
$listView.Location = New-Object System.Drawing.Point($global:labelLeft,$top)
$listView.Size = New-Object System.Drawing.Size($formWidth,$listViewHght)
$listView.View = 'Details'
$listView.FullRowSelect = $true
$listView.GridLines = $true
[void]$listView.Columns.Add("Folder",420)
[void]$listView.Columns.Add("Destination MP4",420)
[void]$listView.Columns.Add("Encode Status",140)
[void]$listView.Columns.Add("Final Status",140)
Set-ListViewStyle -ListView $listView -Mode $currentMode
$form.Controls.Add($listView)


# ------------------------------------------------------------------------
# EncParamDisplay
# Displays encoding parameters based upon $CheckboxEnc.Checked
# =========================================================================
function EncParamDisplay {

   $isVisible = $CheckboxEnc.Checked
    $groupEnc.Visible = $isVisible

    if ($isVisible) {
	$dispEnc = 4*$spacing
    } else {
	$dispEnc = 0
    }

    $top = ((4*$spacing) + $topstrt)
    $btnStart.Top = $top + $dispEnc
     $comboBoxUsing.Top = $top + $dispEnc
    $labelUsing.Top =  $top + $dispEnc
    $btnCancel.Top = $top + $dispEnc
   
    $top = ((5*$spacing) + $topstrt)
    $listView.Top = $top + $dispEnc
    
}

EncParamDisplay

#
# CheckboxEnc.Add_CheckedChanged
#
#
$CheckboxEnc.Add_CheckedChanged({
    EncParamDisplay
    if ($CheckboxEnc.Checked) {
	$CheckboxEnc.BackColor = ([System.Drawing.Color]::FromArgb(100, 100, 100))
    }
    else {
        $CheckboxEnc.BackColor = [System.Drawing.ColorTranslator]::FromHtml("#444")
    }
})

# Update preset list when profile or encoder changes
$comboProfile.Add_SelectedIndexChanged({
    Update-EncoderPresets
})

$comboBoxUsing.Add_SelectedIndexChanged({
    Update-EncoderPresets
})

# Initialize preset list
Update-EncoderPresets

# ----------------------
# Button Cancel Event
# ----------------------
$btnCancel.Add_Click({

    foreach ($job in $global:jobs) {
	if ($job.State -in 'Running','NotStarted') {
	    Stop-Job $job -ErrorAction SilentlyContinue
	}

	Remove-Job $job -Force -ErrorAction SilentlyContinue
    }

    $global:jobs = @()
    $global:fileQueue.Clear()

    $btnStart.Enabled  = $true
    $btnCancel.Enabled = $false
    # stop timer
    $timer.Stop()

    $listView.Items.Clear()
    
    Get-Process ffmpeg -ErrorAction SilentlyContinue |
    Stop-Process -Force

    return
}) # End $btnCancel

$btnStart.DialogResult = [System.Windows.Forms.DialogResult]::OK
$form.AcceptButton = $btnStart

# ----------------------
# Button Start Event
# ----------------------
$btnStart.Add_Click({

    # --- Read inputs directly from GUI ---
    $videoDir			= $textboxVideoDir.Text.Trim()
    $global:destination		= $textboxDest.Text.Trim()
    $global:maxConcurrentJobs	= [int]$textboxMaxJobs.Text

    $global:encoder		= $comboBoxUsing.SelectedItem
    Write-Host "Using Encoder:	    $global:encoder "

     # Get Encoding Profile delected
    $global:selectedEncodingProfile = $comboProfile.SelectedItem
    $global:encodingProfile = $profiles[$global:selectedEncodingProfile]
    Write-Host Encoding Profile:    $global:selectedEncodingProfile
    switch ($global:encoder) {
	"Handbrake" {
	    Write-Host Video:	    $global:encodingProfile.Video.HandBrake
	    Write-Host Audio:	    $global:encodingProfile.Audio.HandBrake
	}	
	"FFmpeg" {
	    Write-Host Video:	    $global:encodingProfile.Video.FFmpeg
	    Write-Host Audio:	    $global:encodingProfile.Audio.FFmpeg
	}
    }	
    Write-Host Encoder Bitrate:		$global:encodingProfile.Audio.Bitrate
    Write-Host Encoder Video Quality:	$global:encodingProfile.Video.Quality

    # Get video override selected
    $global:videoQuality	    = $comboVidQual.SelectedItem.ToString().Trim()
    Write-Host Video Quality override:	 $global:videoQuality

    # Get audio override selected
    $global:selectedAudioProfile = $comboBoxAudio.SelectedItem
    $global:audioProfile =$audioOverride[$global:selectedAudioProfile]

    Write-Host Selected Audio Override:		$global:selectedAudioProfile
    if ($selectedAudioProfile -ne "None") {
	switch ($global:encoder) {
	    "Handbrake" {
		Write-Host Audio Override value:	$global:audioProfile.HandBrake
	    }
	    "FFmpeg" {
		Write-Host   Audio Override value:	$global:audioProfile.FFmpeg
	    }
	}
	Write-Host  Audio Override Channels:    $global:audioProfile.Channels
	Write-Host  Audio Override Bitrate:	    $global:audioProfile.Bitrate
    }

    # Get preset selected
    # Choose preset collection

     $videoSettings = $profiles[$global:selectedEncodingProfile].Video

     $videnc = [string]$videoSettings[$global:encoder]

    if ($videnc -match 'svt.?av1') {
        $presetList = $av1Presets
    }
    elseif ($videnc -match 'nvenc') {
	$presetList = $nvencPresets
    }
    else {
        $presetList = $presets
    }

    $global:selectedPresetValue = $presetList[$comboBoxPreset.SelectedItem]
    write-host "PresetValue:	    $global:selectedPresetValue"

    try {
	$global:minFileSizeBytes = Convert-ToBytes $textboxMinSize.Text
    } catch {
	Write-Host "Error: $_"
	return
    }
    Write-Host "Min File Size:		    $global:minFileSizeBytes bytes"
    
    # --- Validation ---
    if ([string]::IsNullOrWhiteSpace($videoDir) -or -not (Test-Path $videoDir)) {
	Show-Alert -Title "Invalid Video Directory" -Message "Please select a valid video directory."
        $form.DialogResult = [System.Windows.Forms.DialogResult]::None
        return
    }

    if ([string]::IsNullOrWhiteSpace($global:destination)) {
	Show-Alert -Title "Invalid Destination Directory"-Message "Please select a valid destination directory."
        $form.DialogResult = [System.Windows.Forms.DialogResult]::None
        return
    }

    if (-not (Test-Path $global:destination)) {
	Show-Alert -Title "Invalid Destination Directory"-Message "Please select a valid destination directory."
            $form.DialogResult = [System.Windows.Forms.DialogResult]::None
            retur
    }
     # Validate Video Quality only when a value was entered
    if (-not [string]::IsNullOrWhiteSpace($global:videoQuality) -and
	$global:videoQuality -ne '0') {

	$parsedQuality = 0

	if (-not [int]::TryParse(
		[string]$global:videoQuality,
		[ref]$parsedQuality
	    ) -or
	    $parsedQuality -lt 15 -or
	    $parsedQuality -gt 30) {

	    Show-Alert -Title "Invalid Input" -Message "Please enter a valid Video Quality (CRF) number between 15 and 30."
	    $form.DialogResult = [System.Windows.Forms.DialogResult]::None
	    return
	}
    }

   $settings = Import-Settings

    $settings.VideoDir      = $videoDir
    $settings.Destination   = $global:destination
    $settings.VideoQuality  = $global:videoQuality
    $settings.ProfileName   = $global:selectedEncodingProfile
    $settings.MaxJobs       = $global:maxConcurrentJobs
    $settings.MinSize       = $textboxMinSize.Text
    $settings.AudioOverride = $global:selectedAudioProfile
    $settings.Preset        = $comboBoxPreset.SelectedItem



   Save-Settings $settings 

    $btnStart.Enabled  = $false
    $btnCancel.Enabled = $true

    # --- Prepare logs directory ---
    $global:logDir = Join-Path $PSScriptRoot "logs"
    if (-not (Test-Path $global:logDir)) {
        New-Item -ItemType Directory -Path $global:logDir | Out-Null
    }

    # --- Initialize global job tracking ---
    $global:itemMap   = @{}
    $global:successCount = 0
    $global:failCount    = 0
    $global:fileQueue  = [System.Collections.Queue]::new()
    $global:jobs         = @()

    # --- Load video files into queue ---
    $videoFiles = Get-ChildItem -Path  $videoDir -Filter *.mp4
    $i = 0
    $total = $videoFiles.Count
    # Write-Host "Queue=$($global:fileQueue.Count)"
    
    foreach ($videoFile in $videoFiles) {
        $global:fileQueue.Enqueue($videoFile)
    }

    # Write-Host "Queue=$($global:fileQueue.Count)"


    # --- Start timer for throttled job processing ---
    $global:timer = New-Object System.Windows.Forms.Timer
    $global:timer.Interval = 1000

# ----------------------
#  Time Event 
# ----------------------

    $global:timer.Add_Tick({
        # Write-Host "Queue=$($global:fileQueue.Count), Jobs=$($global:jobs.Count), MaxJobs=$($global:maxConcurrentJobs)"
	# Write-Host "videoQuality: $global:videoQuality"
	
	if (-not (Test-Path $global:ffmpegPath)) {
	    Show-Alert -Title "FFmpeg Error"-Message "FFmpeg not found at $global:ffmpegPath"
	    return
	}
	
	# --- Collect running job updates ---
	$running = $global:jobs | Where-Object { $_.State -eq 'Running' }
	foreach ($rj in $running) {
	    $updates = Receive-Job $rj -Keep   # <- IMPORTANT: don't remove them, just peek
	    foreach ($r in $updates) {
		$form.Invoke([Action]{
		    $item = $global:itemMap[$r.Folder]
		    if ($null -ne $item) {
			$item.SubItems[2].Text = $r.FastStatus
			$item.SubItems[3].Text = $r.FinalStatus
		    }
		})
	    }
	}

	$i = 0
	$total = $global:fileQueue.Count

        # Start jobs if slots available
        while (($global:jobs | Where-Object { $_.State -in 'Running','NotStarted' }).Count -lt $global:maxConcurrentJobs -and
               $global:fileQueue.Count -gt 0) {

            $vidfile    = $global:fileQueue.Dequeue()
	    $vidfilename = $vidfile.Name
	    $vidfilePath = $vidfile.FullName
	    $outputFile = Join-Path $global:destination "$vidfilename"
            $logFile    = Join-Path $global:logDir "$vidfilename.log"
	    $i++

	    if ($vidfile.Length -lt $global:minFileSizeBytes) {
		Write-Host "[$i/$total] Skipping (too small): $vidfilename"
		$skippedCount++
		continue
	    }

            # Add row to ListView
            $form.Invoke([Action]{
                $item = $listView.Items.Add($vidfilename)   #Folder
		[void]$item.SubItems.Add($outputFile)	    # Destination
		[void]$item.SubItems.Add("—")	    # Encode status   
                [void]$item.SubItems.Add("—")		    # Final status
                $global:itemMap[$vidfilename] = $item
            })

	    # ------------------
	    #  Start Job Thread
	    # ------------------

            # Start thread job
	    $global:jobs += Start-ThreadJob -Name $vidfilename -ScriptBlock {
                param(
		    $vidfilename,
		    $inputPath,
		    $outputFile,
		    $logFile,
		    $videoQuality,
		    $encoder, 
		    $encodingProfile,
		    $selectedEncodingProfile,
		    $audioProfile,
		    $selectedAudioProfile,
		    $selectedPresetValue,
		    $ffmpegPath,
		    $mcebuddyCLI,
		    $handBrakeCLI,
		    $rootDir,
		    $debug,
		    $debugVerbose
	    )

		$fastStatus     = "Queued"
		$status         = "—"
                $mode   = "fast"
		$log = @()

		 Write-Output ([PSCustomObject]@{
		    Folder         = $vidfilename
		    FastStatus     = $fastStatus
		    FinalStatus    = $status
		 })

		# --- Encoding Variables ---
		# get video parameters based on encoder

		switch ($encoder) {
		    "Handbrake" {
			$videoEncoder	= $encodingProfile.Video.HandBrake
			$audioEncoder	= $encodingProfile.Audio.HandBrake
			$encoderPath	= $handBrakeCLI
		    }	
		    "FFmpeg" {
			$videoEncoder	= $encodingProfile.Video.FFmpeg
			$audioEncoder	= $encodingProfile.Audio.FFmpeg
			$encoderPath	= $ffmpegPath
		    }
		}	
		
		if (-not (Test-Path $encoderPath)) {
		       return
		}
		
		$audioBitrate  = $encodingProfile.Audio.Bitrate

		# check for video qual override
		if ([string]::IsNullOrWhiteSpace($global:videoQuality) -or
		    $global:videoQuality -eq '0') {

		    $videoQuality  = $encodingProfile.Video.Quality
		}

		# see if audio override parameters  video parameters were selected for ffmpeg encode
		$audioChannels = ""

		if ($selectedAudioProfile -ne "None") {
		    switch ($encoder) {
			"Handbrake" {
			    $audioEncoder  = $audioProfile.HandBrake
			    $audioChannels = $audioProfile.Channels
			    $audioBitrate  = $audioProfile.Bitrate
			}
			"FFmpeg" {
			    $audioEncoder  = $audioProfile.FFmpeg
			    $audioChannels = $audioProfile.Channels
			    $audioBitrate  = $audioProfile.Bitrate
			}
		    }	
		}

		if ($debug) {
		  "DEBUG: Encoders -> Video=$videoEncoder, Audio=$audioEncoder, `
			audioChannel=$audioChannels, audioBitrate=$audioBitrate, `
			preset =  $selectedPresetValue Bitrate=${audioBitrate}k, `
			CRF=$videoQuality" |
		    Out-File -FilePath $logFile -Append
		} 
 
		Write-Output ([PSCustomObject]@{
		    Folder        = $vidfilename
		    FastStatus    = "Running..."
		    FinalStatus   = "—"
		})
		
		$FFmpegFunctions = Join-Path $rootDir "etc\FFmpegFunctions.ps1"
		. $FFmpegFunctions

		#
		# Profile  = "Copy"	    $Source   = $inputPath
		# Profile  = "Encode"	    $Source   = $inputPath
		# Profile  = "ConcatCopy    $Source  = $myListPath
		# Profile  = "ConcatEncode" $Source   = $myListPath
		# Profile  = "Handbrake

		$Source   = $inputPath
		 switch ($encoder) {
			"Handbrake" {
			    $vidProfile = "Handbrake"
			}
			
			"FFmpeg" {
			    $vidProfile = "Encode"
			}
		    }	
		
		$args = Get-FFmpegArguments `
		    -RootDir $rootDir `
		    -Profile $vidProfile `
		    -InputPath $Source `
		    -OutputPath $outputFile `
		    -VideoEncoder $videoEncoder `
		    -VideoQuality $videoQuality `
		    -AudioEncoder $audioEncoder `
		    -AudioBitrate $audioBitrate `
		    -AudioChannels $audioChannels `
		    -Preset $selectedPresetValue 

		if ($debug) {
		    "DEBUG: encoder -> $encoder profile -> $vidProfile args -> $args" |
			Out-File -FilePath $logFile -Append
		}

		try {
		    # -- ffmpeg Encode ---
		    $fastStatus = "Running..."

		     $ffmpegOutput = & $encoderPath @args 2>&1 
		     if ($debugVerbose) {
			$ffmpegOutput | Out-File -FilePath $logFile -Append
		    }
		    if ($LASTEXITCODE -eq 0) {
			$fastStatus = "Pass"
			$status = "Success"
		    } else {
			$fastStatus = "fail"
			$status = "failed"
		    }
		
		}
		catch {
		    "$($_.Exception.Message)" | Out-File -FilePath $logFile -Encoding UTF8 -Append
		    $status = "Failed"
		    $fastStatus = "Fail"
		    return
		}
		# Return status to timer loop
		[PSCustomObject]@{
		    Folder        = $vidfilename
		    FastStatus    = $fastStatus
		    FinalStatus   = $status
		}

            } -ArgumentList $vidfilename,
			    $vidfilePath,
			    $outputFile,
			    $logFile,
			    $global:videoQuality,
			    $global:encoder,
			    $global:encodingProfile,
			    $global:selectedEncodingProfile,
			    $global:audioProfile,
			    $global:selectedAudioProfile,
			    $global:selectedPresetValue,
			    $global:ffmpegPath,
			    $global:mcebuddyCLI,
			    $global:handBrakeCLI,
			    $rootDir,
			    $debug,
			    $debugVerbose

	} # end of while jobs

	 # --- Collect finished jobs ---
	$finished = $global:jobs | Where-Object { $_.State -eq 'Completed' }
	foreach ($fj in $finished) {
	    $results = Receive-Job $fj

	    # assume the last object has the FinalStatus
	    $r = $results[-1]
	    # foreach ($r in $results) {
	    $form.Invoke([Action]{
		$item = $global:itemMap[$r.Folder]
		if ($null -ne $item) {
		    $item.SubItems[2].Text = $r.FastStatus
		    $item.SubItems[3].Text = $r.FinalStatus
		}
	    })
	    if ($r.FinalStatus -eq "Success") { $global:successCount++ } else { $global:failCount++ }
	    # }

	    Remove-Job $fj
	    $global:jobs = $global:jobs | Where-Object { $_.Id -ne $fj.Id }
	}

        # Stop timer if done
        if ($global:jobs.Count -eq 0 -and $global:fileQueue.Count -eq 0) {
            $global:timer.Stop()
            Write-Host "Total Success: $($global:successCount)"
            Write-Host "Total Failed : $($global:failCount)"

	    $btnStart.Enabled  = $true
	    $btnCancel.Enabled = $false

	    $form.Invoke([Action]{
		$item = $listView.Items.Add("All Jobs Completed")
		[void]$item.SubItems.Add("Success: $($global:successCount)")
		[void]$item.SubItems.Add("Failed: $($global:failCount)")
		[void]$item.SubItems.Add("Finished")
	    })
	}

    })  # end of timer event handler

    $global:timer.Start()

}) # End $btnStart


# Use last control to determine needed height
$bottomMostButton = $listView
$neededHeight = $bottomMostButton.Bottom + 50
$form.Height = $neededHeight

# --- Show the form ---
[System.Windows.Forms.Application]::Run($form)
# [System.Windows.Forms.Application]::EnableVisualStyles()
