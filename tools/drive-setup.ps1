# Opens a local setup guide for a personalized Attendify Drive setup folder.
param([Parameter(Mandatory)][string]$Folder)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$scriptPath=Join-Path $Folder 'Code.gs'
$manifestPath=Join-Path $Folder 'appsscript.json'
$dest=Join-Path $Folder 'client-id.txt'
if(!(Test-Path -LiteralPath $scriptPath) -or !(Test-Path -LiteralPath $manifestPath)){throw 'Open the extracted setup folder for your class.'}
$form=[Windows.Forms.Form]::new()
$form.Text='Attendify | Google Drive setup'
$form.StartPosition='CenterScreen'
$form.ClientSize=[Drawing.Size]::new(600,612)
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
$null=Add-GuideText 15 32 'attendify.   /   Google Drive setup' -Title
$null=Add-GuideText 50 49 'Open a private Google Apps Script project. In Project Settings, enable Show appsscript.json manifest file in editor. Return to Editor.'
$null=Add-GuideText 105 29 '1.   Set the permissions' -Title
$null=Add-GuideText 136 42 'Click below. In appsscript.json, press Ctrl+A, Ctrl+V and Ctrl+S.'
Add-GuideAction 173 'Copy appsscript.json' {
 [Windows.Forms.Clipboard]::SetText([IO.File]::ReadAllText($manifestPath))
 $this.Text='Copied appsscript.json'
}
$null=Add-GuideText 224 29 '2.   Add the class script' -Title
$null=Add-GuideText 254 42 'Click below. In Code.gs, press Ctrl+A, Ctrl+V and Ctrl+S. Select showClientId, then Run. Review and approve the permissions in Google.'
Add-GuideAction 303 'Copy Code.gs' {
 [Windows.Forms.Clipboard]::SetText([IO.File]::ReadAllText($scriptPath))
 $this.Text='Copied Code.gs'
}
$null=Add-GuideText 354 30 '3.   Identify this script' -Title
$null=Add-GuideText 387 43 'Paste only the public client ID from the Execution log below. It ends in .apps.googleusercontent.com. Never paste a password, token or secret.'
$field=[Windows.Forms.TextBox]::new()
$field.SetBounds(24,437,550,28)
$field.MaxLength=200
$form.Controls.Add($field)
Add-GuideAction 477 'Save client ID on this PC' {
 $id=$field.Text.Trim()
 if($id -cnotmatch '^[a-zA-Z0-9_-]{4,140}\.apps\.googleusercontent\.com$'){
  $note.Text='Please copy the full public client ID from the execution log.'
  return
 }
 try{
  [IO.File]::WriteAllText($dest,$id,[Text.UTF8Encoding]::new($false))
  $this.Text='Client ID saved'
  $note.Text='Saved locally. Wait for confirmation in chat before running installMirror in Google Apps Script.'
 }catch{$note.Text='Unable to save. Check folder permissions.'}
}
$note=Add-GuideText 529 69 'After the project owner adds this client ID to Supabase, run installMirror once. Keep the script and its Drive folder private.'
$note.ForeColor=[Drawing.ColorTranslator]::FromHtml('#21549b')
$form.Add_Shown({$form.Activate()})
[void]$form.ShowDialog()
$form.Dispose()
