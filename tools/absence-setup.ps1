# Add optional email notices to the existing private class script.
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$scriptPath=Join-Path $PSScriptRoot '..\app\assets\drive\Absences.gs'
$manifestPath=Join-Path $PSScriptRoot '..\app\assets\drive\mail-manifest.json'
$form=[Windows.Forms.Form]::new()
$form.Text='Attendify | Absence email setup'
$form.StartPosition='CenterScreen'
$form.ClientSize=[Drawing.Size]::new(600,650)
$form.BackColor=[Drawing.Color]::White
$form.AutoScaleMode='Dpi'
$form.AutoScroll=$true
$form.Font=[Drawing.Font]::new('Segoe UI',10)
$form.ForeColor=[Drawing.ColorTranslator]::FromHtml('#243448')
$form.MaximizeBox=$false
function Add-GuideText([int]$y,[int]$h,[string]$text,[switch]$Title){
 $label=[Windows.Forms.Label]::new()
 $label.SetBounds(24,$y,552,$h)
 if($Title){$label.Font=[Drawing.Font]::new('Segoe UI Semibold',13)}
 $label.Text=$text
 $form.Controls.Add($label)
 return $label
}
function Add-GuideAction([int]$y,[string]$text,[scriptblock]$handler){
 $button=[Windows.Forms.Button]::new()
 $button.SetBounds(24,$y,260,36)
 $button.Text=$text
 $button.FlatStyle='Flat'
 $button.BackColor=[Drawing.ColorTranslator]::FromHtml('#215dda')
 $button.ForeColor=[Drawing.Color]::White
 $button.Add_Click($handler)
 $form.Controls.Add($button)
}

$null=Add-GuideText 14 35 'attendify.   /   Absence emails' -Title
$null=Add-GuideText 50 54 'Use the linked Google account. Open the existing Attendify project with installMirror. Keep the current Code.gs file and Drive trigger.'
Add-GuideAction 106 'Open Google Apps Script' {
 Start-Process 'https://script.google.com/home'
}
$null=Add-GuideText 158 32 '1.   Update appsscript.json' -Title
$null=Add-GuideText 192 49 'In the Apps Script editor, replace appsscript.json with the copy below. It adds permission to send mail. If hidden, enable the manifest in Project Settings.'
Add-GuideAction 249 'Copy manifest' {
 [Windows.Forms.Clipboard]::SetText([IO.File]::ReadAllText($manifestPath))
 $this.Text='Copied manifest'
}
$null=Add-GuideText 301 32 '2.   Add a file named Absences' -Title
$null=Add-GuideText 334 54 'Beside Files, click + then Script. Name it Absences. In Absences.gs, replace the sample text with the copy below. Save both files.'
Add-GuideAction 393 'Copy Absences.gs' {
 [Windows.Forms.Clipboard]::SetText([IO.File]::ReadAllText($scriptPath))
 $this.Text='Copied Absences.gs'
}
$null=Add-GuideText 446 35 '3.   Select installAbsenceEmails and click Run' -Title
$null=Add-GuideText 482 94 'Review and authorize sending from your account in Google. Confirm "Absence email schedule active" in Execution log. No email is sent during setup. Later sessions can send individual notices to absent students. Use stopAbsenceEmails to disable mail.'
$null=Add-GuideText 580 55 'Close this window when done. Never share a code, password, token or student email in chat.'
$form.Add_Shown({$form.Activate()})
[void]$form.ShowDialog()
$form.Dispose()
