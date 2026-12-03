# ============================================================
#  Add-NetworkPrinter.ps1
#  Lets you check network printers to connect or disconnect,
#  and add or remove printer paths from a saved list.
# ============================================================

# --- Load Windows tools -------------------------------------
Add-Type -AssemblyName System.Windows.Forms        # Lets us create windows and buttons.
Add-Type -AssemblyName Microsoft.VisualBasic       # Lets us show a text entry box.
[System.Windows.Forms.Application]::EnableVisualStyles()   # Use the modern Windows look.

# --- Saved printer list -------------------------------------
# Every printer path is kept in this file so changes last between launches.
$printerFile = Join-Path $env:LOCALAPPDATA 'NetworkPrinterMenu-Paths.txt'
$seededFlag  = Join-Path $env:LOCALAPPDATA 'NetworkPrinterMenu-Seeded.txt'   # Marks that the defaults were already added.

# Printers to start with the first time the menu runs.
$defaultPrinters = @(
    '\\Server\ExamplePrinter-1'
    '\\Server\ExamplePrinter-2'
)

if (-not (Test-Path -LiteralPath $seededFlag)) {                            # Defaults not added yet on this computer?
    $existing = @()
    if (Test-Path -LiteralPath $printerFile) {                              # Keep any paths from the old version.
        $existing = @(Get-Content -LiteralPath $printerFile -Encoding UTF8 | Where-Object { $_.Trim() })
    }
    $merged = @($existing + $defaultPrinters | Select-Object -Unique)       # Combine the lists and drop duplicates.
    Set-Content -LiteralPath $printerFile -Value $merged -Encoding UTF8     # Save the combined list.
    Set-Content -LiteralPath $seededFlag -Value (Get-Date) -Encoding UTF8   # Note that this is done, so it only happens once.
}

# --- Main window --------------------------------------------
$form = New-Object System.Windows.Forms.Form
$form.Text = 'Add Network Printers'                # Title shown at the top of the window.
$form.ClientSize = '420,345'                       # Inside of the window: 420 wide, 345 tall.
$form.StartPosition = 'CenterScreen'               # Open in the center of the screen.
$form.FormBorderStyle = 'FixedDialog'              # Stop the window from being resized.
$form.MaximizeBox = $false                         # Hide the maximize button.

# --- Instruction label --------------------------------------
$label = New-Object System.Windows.Forms.Label
$label.Text = 'Check the printers you want to add or remove.'   # Text shown above the list.
$label.Location = '15,15'                          # 15 pixels from the left and top.
$label.AutoSize = $true                            # Size the label to fit its text.
$form.Controls.Add($label)

# --- Printer checklist --------------------------------------
$printerList = New-Object System.Windows.Forms.CheckedListBox
$printerList.Location = '15,45'                    # Below the label.
$printerList.Size = '390,190'                      # 390 wide, 190 tall.
$printerList.CheckOnClick = $true                  # One click checks or unchecks.
$form.Controls.Add($printerList)

# Fill the list from the saved file.
foreach ($savedPath in Get-Content -LiteralPath $printerFile -Encoding UTF8) {
    $savedPath = $savedPath.Trim()                                       # Remove extra spaces.
    if ($savedPath -and $printerList.Items -notcontains $savedPath) {    # Skip blank lines and duplicates.
        [void]$printerList.Items.Add($savedPath)                         # Show the path as a checkbox.
    }
}

# --- Helper functions ---------------------------------------

# Creates a button and puts it on the window.
function New-Button($text, $location, $size) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.Location = $location
    $b.Size = $size
    $form.Controls.Add($b)
    return $b
}

# Returns the checked paths, or shows a message and returns nothing if none are checked.
function Get-CheckedPaths {
    $paths = @($printerList.CheckedItems)          # Copy so the list can change safely.
    if ($paths.Count -eq 0) {
        [void][System.Windows.Forms.MessageBox]::Show($form, 'Check at least one printer.')
    }
    return ,$paths                                 # The comma keeps it as a list, even with one item.
}

# Shows one popup listing what worked and what failed.
function Show-Summary($title, $successLabel, $successes, $failures) {
    $msg = ''
    if ($successes.Count) { $msg += "$successLabel`n  " + ($successes -join "`n  ") + "`n`n" }
    if ($failures.Count)  { $msg += "Failed:`n  "      + ($failures  -join "`n  ") }
    [void][System.Windows.Forms.MessageBox]::Show($form, $msg.Trim(), $title)
}

# --- Buttons (top row) --------------------------------------
$addButton        = New-Button 'Add Selected Printers' '15,245'  '160,35'
$disconnectButton = New-Button 'Disconnect Printer'    '185,245' '130,35'
$exitButton       = New-Button 'Exit'                  '325,245' '80,35'

# --- Buttons (bottom row) -----------------------------------
$newPathButton    = New-Button 'New Printer Path'      '15,290'  '180,35'
$forgetButton     = New-Button 'Remove from List'      '205,290' '200,35'

$form.CancelButton = $exitButton                   # The Esc key also exits.

# --- Add Selected Printers ----------------------------------
$addButton.Add_Click({
    $paths = Get-CheckedPaths
    if ($paths.Count -eq 0) { return }             # Nothing checked, so stop.

    $form.Cursor = 'WaitCursor'                    # Show the busy cursor while connecting.
    $done = @(); $failed = @()                     # Track the results for the summary.

    foreach ($printerPath in $paths) {
        try {
            Add-Printer -ConnectionName $printerPath -ErrorAction Stop   # Connect the shared printer.
            $done += $printerPath
        }
        catch {
            $failed += "$printerPath - $($_.Exception.Message)"          # Save the reason Windows gave.
        }
    }

    $form.Cursor = 'Default'
    Show-Summary 'Add Printers' 'Connected:' $done $failed
})

# --- Disconnect Printer -------------------------------------
$disconnectButton.Add_Click({
    $paths = Get-CheckedPaths
    if ($paths.Count -eq 0) { return }

    # Ask before disconnecting.
    $answer = [System.Windows.Forms.MessageBox]::Show(
        $form,
        "Disconnect these printers from this computer?`n`n" + ($paths -join "`n"),
        'Confirm Disconnect',
        [System.Windows.Forms.MessageBoxButtons]::YesNo)
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }   # User said No.

    $form.Cursor = 'WaitCursor'
    $done = @(); $failed = @()

    foreach ($printerPath in $paths) {
        try {
            Remove-Printer -Name $printerPath -ErrorAction Stop   # Remove the printer connection.
            $done += $printerPath
        }
        catch {
            $failed += "$printerPath - $($_.Exception.Message)"
        }
    }

    $form.Cursor = 'Default'
    Show-Summary 'Disconnect Printers' 'Disconnected:' $done $failed
})

# --- Exit ---------------------------------------------------
$exitButton.Add_Click({ $form.Close() })           # Close the window.

# --- New Printer Path ---------------------------------------
$newPathButton.Add_Click({
    # Ask the user to type a printer path.
    $newPath = [Microsoft.VisualBasic.Interaction]::InputBox(
        'Enter the shared path, for example \\server\NewPrinter.',
        'New Printer Path').Trim()

    if (-not $newPath) { return }                  # Stop if canceled or left blank.

    # Must look like \\server\printer.
    if ($newPath -notmatch '^\\\\[^\\/\s]+\\[^\\/]+$') {
        [void][System.Windows.Forms.MessageBox]::Show($form, 'Use the format \\server\printer.')
        return
    }

    # Don't add the same path twice.
    if ($printerList.Items -contains $newPath) {
        [void][System.Windows.Forms.MessageBox]::Show($form, 'This printer is already in the list.')
        return
    }

    try {
        Add-Content -LiteralPath $printerFile -Value $newPath -Encoding UTF8 -ErrorAction Stop   # Save it for next time.
        [void]$printerList.Items.Add($newPath)                                                    # Show it in the list.
    }
    catch {
        [void][System.Windows.Forms.MessageBox]::Show($form, "Could not save the path.`n$($_.Exception.Message)")
    }
})

# --- Remove from List ---------------------------------------
# Only removes the path from the menu. It does NOT disconnect the printer.
$forgetButton.Add_Click({
    $paths = Get-CheckedPaths
    if ($paths.Count -eq 0) { return }

    # Keep only the paths the user left unchecked.
    $remaining = @($printerList.Items | Where-Object { $_ -notin $paths })

    try {
        Set-Content -LiteralPath $printerFile -Value $remaining -Encoding UTF8 -ErrorAction Stop   # Save the shorter list first.
        foreach ($p in $paths) { $printerList.Items.Remove($p) }                                   # Then update the screen.
    }
    catch {
        [void][System.Windows.Forms.MessageBox]::Show($form, "Could not update the list.`n$($_.Exception.Message)")
    }
})

# --- Show the window ----------------------------------------
[void]$form.ShowDialog()   # Show the window and wait until it's closed.
$form.Dispose()            # Free up memory when done.
