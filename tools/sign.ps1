#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$out = 'D:\chat\Fkace\sign_result.txt'
"=== 签名流程 $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===" | Set-Content $out -Encoding utf8

function W($m) { Add-Content $out $m -Encoding utf8 }

try {
    # 1. 造自签名代码签名证书
    $cert = Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert -ErrorAction SilentlyContinue |
            Where-Object { $_.Subject -eq 'CN=pORSERX' } |
            Sort-Object NotAfter -Descending | Select-Object -First 1

    if (-not $cert) {
        W "创建新证书 CN=pORSERX ..."
        $cert = New-SelfSignedCertificate `
            -Type CodeSigningCert `
            -Subject 'CN=pORSERX' `
            -KeyUsage DigitalSignature `
            -FriendlyName 'Fkace Code Signing' `
            -CertStoreLocation 'Cert:\CurrentUser\My' `
            -NotAfter (Get-Date).AddYears(3) `
            -KeyExportPolicy Exportable
        W ("  指纹: " + $cert.Thumbprint)
    } else {
        W ("复用已有证书: " + $cert.Thumbprint)
    }

    # 2. 导出并装进受信任根
    $cerPath = 'D:\chat\Fkace\pORSERX.cer'
    Export-Certificate -Cert $cert -FilePath $cerPath -Force | Out-Null
    W "已导出: $cerPath"

    $inRoot = Get-ChildItem Cert:\CurrentUser\Root -ErrorAction SilentlyContinue |
              Where-Object { $_.Thumbprint -eq $cert.Thumbprint }
    if (-not $inRoot) {
        Import-Certificate -FilePath $cerPath -CertStoreLocation 'Cert:\CurrentUser\Root' | Out-Null
        W "已装入 CurrentUser\Root"
    } else {
        W "已在 CurrentUser\Root"
    }

    # 3. 签名
    $targets = @(
        'D:\chat\Fkace\dist\Fkace.exe',
        'D:\chat\Fkace\publish_dir\Fkace.exe'
    )
    foreach ($t in $targets) {
        if (-not (Test-Path $t)) { W "跳过（不存在）: $t"; continue }
        W "签名: $t"
        $r = Set-AuthenticodeSignature -FilePath $t -Certificate $cert -HashAlgorithm SHA256
        W ("  结果: " + $r.Status + "  " + $r.StatusMessage)
    }

    # 4. 验证
    W ""
    W "=== 验证 ==="
    foreach ($t in $targets) {
        if (-not (Test-Path $t)) { continue }
        $s = Get-AuthenticodeSignature $t
        W ("{0}`n  状态={1}`n  签名者={2}`n  颁发者={3}" -f (Split-Path $t -Leaf), $s.Status, $s.SignerCertificate.Subject, $s.SignerCertificate.Issuer)
    }
    W ""
    W "完成"
}
catch {
    W ("失败: " + $_.Exception.Message)
    W $_.ScriptStackTrace
}
