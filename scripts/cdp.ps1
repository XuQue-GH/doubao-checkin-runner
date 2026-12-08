param([string]$Url, [string]$ExprFile, [string]$OutFile)
$expr = Get-Content -Raw -Encoding UTF8 $ExprFile
$ws = [System.Net.WebSockets.ClientWebSocket]::new()
$ct = [System.Threading.CancellationToken]::None
$ws.ConnectAsync([Uri]$Url, $ct).Wait()
$payload = @{ id = 1; method = 'Runtime.evaluate'; params = @{ expression = $expr; returnByValue = $true; awaitPromise = $true } } | ConvertTo-Json -Depth 8 -Compress
$bytes = [Text.Encoding]::UTF8.GetBytes($payload)
$seg = [System.ArraySegment[byte]]::new($bytes)
$ws.SendAsync($seg, [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $ct).Wait()
$buf = New-Object byte[] 131072
$ms = New-Object System.IO.MemoryStream
do {
  $task = $ws.ReceiveAsync([System.ArraySegment[byte]]::new($buf), $ct)
  $task.Wait()
  $ms.Write($buf, 0, $task.Result.Count)
} while (-not $task.Result.EndOfMessage)
$text = [Text.Encoding]::UTF8.GetString($ms.ToArray())
$text | Out-File -Encoding utf8 $OutFile
$ws.Dispose()
