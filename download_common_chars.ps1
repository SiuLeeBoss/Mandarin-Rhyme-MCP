$url = "https://zidian.900cha.com/changyongzi.html"
$content = (Invoke-WebRequest -Uri $url).Content
$regex = "[\u4e00-\u9fa5]"
$matches = [Regex]::Matches($content, $regex)
$chars = $matches | ForEach-Object { $_.Value }
$text = $chars -join ""
$text | Out-File -Encoding utf8 "data/common_chars.txt"
