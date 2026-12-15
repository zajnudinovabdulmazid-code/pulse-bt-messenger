$Host.UI.RawUI.WindowTitle = "PULSE BUILD COMPLETE!"
Clear-Host
$colors = @('Red','Yellow','Green','Cyan','Blue','Magenta')
$lines = @(
    "  ____  _   _ _     ____  _____   ____  _____    _    ______   ___ ",
    " |  _ \| | | | |   / ___|| ____| |  _ \| ____|  / \  |  _ \ \ / / |",
    " | |_) | | | | |   \___ \|  _|   | |_) |  _|   / _ \ | | | \ V /| |",
    " |  __/| |_| | |___ ___) | |___  |  _ <| |___ / ___ \| |_| || | |_|",
    " |_|    \___/|_____|____/|_____| |_| \_\_____/_/   \_\____/ |_| (_)",
    "",
    "  >>> iOS .ipa & Android .apk are READY in GitHub Actions! <<<",
    "  https://github.com/zajnudinovabdulmazid-code/pulse-bt-messenger/actions",
    ""
)

for ($i = 0; $i -lt 3; $i++) {
    Clear-Host
    Write-Host ""
    foreach ($line in $lines) {
        $chars = $line.ToCharArray()
        for ($c = 0; $c -lt $chars.Length; $c++) {
            $col = $colors[($c + $i) % $colors.Length]
            Write-Host -NoNewline $chars[$c] -ForegroundColor $col
        }
        Write-Host ""
    }
    Start-Sleep -Milliseconds 350
}

Write-Host "Press any key to close..." -ForegroundColor White
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
