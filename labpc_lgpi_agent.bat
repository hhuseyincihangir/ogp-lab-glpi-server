@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

:: ==============================================================================
:: 1. AYARLAR (SADECE BU BOLUMU KENDI BILGILERINIZE GORE DUZENLEYIN)
:: ==============================================================================
set "DEBUG=true"
set "GLPI_SERVER=http://155.223.34.82:8080/front/inventory.php"
set "GLPI_AGENT_USER=glpi"
set "GLPI_AGENT_PASS=hxbypfGqjKBcdeD9XfOU4zk1"
:: NOT: Ayni klasorde rr.env varsa RR_USER ve RR_PASS degerleri rr.env dosyasindaki
:: degerlerle degistirilir. rr.env yoksa asagidaki varsayilanlar kullanilir.
set "RR_USER=administrator"
set "RR_PASS=REBOOT_RESTORE_SIFRENIZ"
set "GLPI_AGENT_URL=https://github.com/glpi-project/glpi-agent/releases/download/1.22/GLPI-Agent-1.22-x64.msi"
:: MSI_SOURCE: local = betikle ayni klasordeki MSI dosyasini kullan, download = GLPI_AGENT_URL adresinden indir
set "MSI_SOURCE=local"
set "MSI_LOCAL_NAME=GLPI-Agent.msi"

set "SCRIPT_DIR=%~dp0"
set "LOG_FILE=%SCRIPT_DIR%GLPI_OtoKurulum_%COMPUTERNAME%.log"
set "MSI_LOG=%SCRIPT_DIR%GLPI_MSI_Install_%COMPUTERNAME%.log"
set "LOCAL_MSI=%SCRIPT_DIR%%MSI_LOCAL_NAME%"
set "TEMP_MSI=%TEMP%\GLPI-Agent.msi"
set "INSTALL_MSI="

set "RR_ENV_FILE=%SCRIPT_DIR%rr.env"
if exist "%RR_ENV_FILE%" goto :rr_env_load
goto :rr_env_done
:rr_env_load
for /f "usebackq tokens=1,* delims==" %%a in ("%RR_ENV_FILE%") do (
    if /i "%%a"=="RR_USER" set "RR_USER=%%b"
    if /i "%%a"=="RR_PASS" set "RR_PASS=%%b"
)
:rr_env_done

if /i "%DEBUG%"=="true" (
    echo ================================================== > "%LOG_FILE%"
    echo [%DATE% %TIME%] Kurulum Basladi - PC: %COMPUTERNAME% >> "%LOG_FILE%"
    echo ================================================== >> "%LOG_FILE%"
)

:: ==============================================================================
:: 2. YONETICI YETKISI (ADMIN) KONTROLU
:: ==============================================================================
net session >nul 2>&1
set "RC=%ERRORLEVEL%"
if !RC! neq 0 (
    echo [HATA] Yonetici yetkisi yok^! Script yonetici olarak yeniden baslatiliyor...
    if /i "%DEBUG%"=="true" echo [HATA] Yonetici yetkisi yok, UAC istendi. >> "%LOG_FILE%"
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b 1
)
echo [1/6] Yonetici yetkisi dogrulandi.
if /i "%DEBUG%"=="true" echo [OK] Yonetici yetkisi dogrulandi. >> "%LOG_FILE%"

:: ==============================================================================
:: 3. REBOOT RESTORE RX PRO (ShdCmd.exe) YOLUNU OTOMATIK BUL
:: ==============================================================================
set "RR_PATH="
set "RC=0"
for %%P in (
    "C:\Program Files\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files (x86)\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files\Shield\ShdCmd.exe"
    "C:\Program Files (x86)\Shield\ShdCmd.exe"
) do (
    if exist %%P set "RR_PATH=%%~P"
)

if defined RR_PATH goto :rr_found
echo [UYARI] ShdCmd.exe standart yollarda bulunamadi, diskte araniyor...
if /i "%DEBUG%"=="true" echo [UYARI] ShdCmd.exe standart yollarda yok, arama yapiliyor... >> "%LOG_FILE%"
for /f "delims=" %%F in ('dir /s /b "C:\Program Files\*ShdCmd*.exe" "C:\Program Files (x86)\*ShdCmd*.exe" 2^>nul') do set "RR_PATH=%%F"
:rr_found

if not defined RR_PATH (
    echo [HATA] Reboot Restore Rx Pro ^(ShdCmd.exe^) bulunamadi^!
    if /i "%DEBUG%"=="true" echo [HATA] ShdCmd.exe bulunamadi. Islem durduruldu. >> "%LOG_FILE%"
    goto HATA_CIKIS
)
echo [2/6] Reboot Restore Rx Pro bulundu: "%RR_PATH%"
if /i "%DEBUG%"=="true" echo [OK] ShdCmd.exe yolu: %RR_PATH% >> "%LOG_FILE%"

:: ==============================================================================
:: 4. RESTORE ON DEMAND MODUNA AL (/ResMode /disable)
:: ==============================================================================
echo [3/6] Reboot Restore Rx Pro Restore on Demand moduna aliniyor...
"%RR_PATH%" /ResMode /disable /u "%RR_USER%" /p "%RR_PASS%" >> "%LOG_FILE%" 2>&1
set "RC=%ERRORLEVEL%"
if !RC! equ 0 goto :resmode_ok
echo [UYARI] Restore on Demand etkinlestirilemedi, onceki yarim kalmis koruma durumu olabilir, normalize ediliyor...
if /i "%DEBUG%"=="true" echo [UYARI] /ResMode /disable hata kodu: !RC! >> "%LOG_FILE%"
"%RR_PATH%" /protect enable /u "%RR_USER%" /p "%RR_PASS%" >> "%LOG_FILE%" 2>&1
set "RC=%ERRORLEVEL%"
if !RC! neq 0 goto :resmode_fail
"%RR_PATH%" /ResMode /disable /u "%RR_USER%" /p "%RR_PASS%" >> "%LOG_FILE%" 2>&1
set "RC=%ERRORLEVEL%"
if !RC! equ 0 goto :resmode_ok
:resmode_fail
echo [HATA] Restore on Demand etkinlestirilemedi^! Kullanici adi/sifre yanlis veya koruma durumu bozuk olabilir, hata kodu: !RC!
if /i "%DEBUG%"=="true" echo [HATA] /ResMode /disable hata kodu: !RC! >> "%LOG_FILE%"
goto HATA_CIKIS
:resmode_ok
if /i "%DEBUG%"=="true" echo [OK] Restore on Demand modu etkinlestirildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 5. GLPI AGENT KURULUM DOSYASINI HAZIRLA (YEREL VEYA INDIRME)
:: ==============================================================================
if /i "%MSI_SOURCE%"=="local" goto :msi_local
if /i "%MSI_SOURCE%"=="download" goto :msi_download
echo [HATA] Gecersiz MSI_SOURCE degeri: %MSI_SOURCE% - local veya download olmali.
if /i "%DEBUG%"=="true" echo [HATA] Gecersiz MSI_SOURCE degeri: %MSI_SOURCE% >> "%LOG_FILE%"
goto KORUMAYI_GERI_AC_HATA

:msi_local
if exist "%LOCAL_MSI%" goto :msi_local_ok
echo [HATA] Yerel MSI bulunamadi: %LOCAL_MSI%
if /i "%DEBUG%"=="true" echo [HATA] Yerel MSI bulunamadi: %LOCAL_MSI% >> "%LOG_FILE%"
goto KORUMAYI_GERI_AC_HATA
:msi_local_ok
echo [4/6] Ayni klasorde yerel GLPI-Agent.msi bulundu, indirime gerek yok.
set "INSTALL_MSI=%LOCAL_MSI%"
if /i "%DEBUG%"=="true" echo [OK] Yerel MSI kullanilacak: %LOCAL_MSI% >> "%LOG_FILE%"
goto :install_agent

:msi_download
echo [4/6] GLPI-Agent.msi indiriliyor...
powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%GLPI_AGENT_URL%' -OutFile '%TEMP_MSI%' -ErrorAction Stop } catch { exit 1 }"
set "RC=%ERRORLEVEL%"
if !RC! neq 0 (
    echo [HATA] GLPI-Agent.msi indirilemedi^! Internet baglantisi veya URL hatali.
    if /i "%DEBUG%"=="true" echo [HATA] GLPI-Agent.msi indirilemedi, internet baglantisi veya URL hatali.>>"%LOG_FILE%"
    if /i "%DEBUG%"=="true" echo [HATA] Indirme basarisiz, hata kodu: !RC! >> "%LOG_FILE%"
    goto KORUMAYI_GERI_AC_HATA
)
if not exist "%TEMP_MSI%" (
    echo [HATA] Indirilen MSI dosyasi bulunamadi.
    if /i "%DEBUG%"=="true" echo [HATA] TEMP_MSI olusturulamadi. >> "%LOG_FILE%"
    goto KORUMAYI_GERI_AC_HATA
)
set "INSTALL_MSI=%TEMP_MSI%"
if /i "%DEBUG%"=="true" echo [OK] MSI basariyla indirildi. >> "%LOG_FILE%"

:install_agent

:: ==============================================================================
:: 6. GLPI AGENT'I SESSIZ KUR VE ILK ENVANTERI GONDER
:: ==============================================================================
echo [5/6] GLPI Agent sessizce kuruluyor...
msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" USER="%GLPI_AGENT_USER%" PASSWORD="%GLPI_AGENT_PASS%" EXECMODE=1 RUNNOW=1 /L*v "%MSI_LOG%"
set "MSI_ERR=%ERRORLEVEL%"
if !MSI_ERR! neq 0 if !MSI_ERR! neq 3010 (
    echo [HATA] GLPI Agent kurulumu basarisiz^! MSI hata kodu: !MSI_ERR!
    if /i "%DEBUG%"=="true" echo [HATA] msiexec hata kodu: !MSI_ERR! >> "%LOG_FILE%"
    goto KORUMAYI_GERI_AC_HATA
)
if !MSI_ERR! equ 1641 goto :installed

:installed
:: Servisin ayaga kalkmasi ve yeni yapilandirmanin uygulanmasi icin servisi yeniden baslat
timeout /t 15 /nobreak >nul 2>&1
sc query "glpi-agent" | find "RUNNING" >nul
set "RC=%ERRORLEVEL%"
if !RC! neq 0 goto :service_start
net stop "glpi-agent" >> "%LOG_FILE%" 2>&1
timeout /t 3 /nobreak >nul 2>&1
:service_start
sc config "glpi-agent" start= auto >> "%LOG_FILE%" 2>&1
net start "glpi-agent" >> "%LOG_FILE%" 2>&1
timeout /t 5 /nobreak >nul 2>&1
sc query "glpi-agent" | find "RUNNING" >nul
set "RC=%ERRORLEVEL%"
if !RC! neq 0 (
    echo [HATA] GLPI Agent servisi baslatilamadi.
    if /i "%DEBUG%"=="true" echo [HATA] Servis baslatilamadi, kurulum dogrulanamadi. >> "%LOG_FILE%"
    goto KORUMAYI_GERI_AC_HATA
)
if /i "%DEBUG%"=="true" echo [OK] GLPI Agent kuruldu ve servis aktif edildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 7. GECICI DOSYALARI TEMIZLE - LOGLAR BASARI SONRASI SILINIR
:: ==============================================================================
echo [6/6] Gecici dosyalar temizleniyor, snapshot aliniyor ve restore modu geri aciliyor...
if exist "%TEMP_MSI%" del /f /q "%TEMP_MSI%" >nul 2>&1

:: ==============================================================================
:: 8. YENI BASELINE AL (/Snapshot), RESTORE MODUNU GERI AC (/ResMode /restart) VE REBOOT ET
:: ==============================================================================
"%RR_PATH%" /Snapshot /u "%RR_USER%" /p "%RR_PASS%" >>"%LOG_FILE%" 2>&1
set "RC=%ERRORLEVEL%"
if !RC! neq 0 (
    echo [HATA] Snapshot guncellenemedi ^(/Snapshot hata kodu: !RC!^)^!
    goto HATA_CIKIS_REBOOT_YOK
)
if /i "%DEBUG%"=="true" echo [OK] Yeni baseline olusturuldu. >> "%LOG_FILE%"
"%RR_PATH%" /ResMode /restart /u "%RR_USER%" /p "%RR_PASS%" >>"%LOG_FILE%" 2>&1
set "RC=%ERRORLEVEL%"
if !RC! neq 0 (
    echo [HATA] Restore modu geri acilamadi ^(/ResMode /restart hata kodu: !RC!^)^!
    goto HATA_CIKIS_REBOOT_YOK
)
if /i "%DEBUG%"=="true" echo [OK] Restore on every reboot modu geri acildi. >> "%LOG_FILE%"

echo [OK] Kurulum dosyalari temizleniyor: MSI ve log dosyalari siliniyor.
if exist "%TEMP_MSI%" del /f /q "%TEMP_MSI%" >nul 2>&1
if exist "%LOCAL_MSI%" del /f /q "%LOCAL_MSI%" >nul 2>&1
if exist "%MSI_LOG%" del /f /q "%MSI_LOG%" >nul 2>&1
if exist "%LOG_FILE%" del /f /q "%LOG_FILE%" >nul 2>&1

echo [TAMAM] Tum islemler basarili^! Bilgisayar 10 saniye icinde yeniden baslatilacak...
shutdown /r /t 10 /c "GLPI Agent kurulumu tamamlandi. Sistem yeniden baslatiliyor."
powershell -NoProfile -Command "Start-Sleep -Seconds 3; Remove-Item -LiteralPath '%~f0' -Force -ErrorAction SilentlyContinue" >nul 2>&1
exit /b 0

:: ==============================================================================
:: HATA DURUMU (FAIL-SAFE): SNAPSHOT ALINMAZ, KORUMA GERI ACILIR, LOG/BAT KALIR
:: ==============================================================================
:KORUMAYI_GERI_AC_HATA
echo [GUVENLIK] Hata olustugu icin restore modu geri aciliyor...
"%RR_PATH%" /ResMode /restart /u "%RR_USER%" /p "%RR_PASS%" >> "%LOG_FILE%" 2>&1

:HATA_CIKIS
echo.
echo [ISLEM DURDURULDU] Hata olustugu icin .bat ve .log dosyalari SILINMEDI.
if /i "%DEBUG%"=="true" (
    echo [ISLEM DURDURULDU] Snapshot alinmadi, dosyalar inceleme icin korundu. >> "%LOG_FILE%"
    echo Log dosyasi: %LOG_FILE%
)
pause
exit /b 1

:HATA_CIKIS_REBOOT_YOK
echo.
echo [HATA] Baseline veya restore adiminda hata olustu.
echo [GUVENLIK] Hata olustugu icin restore modu geri aciliyor...
"%RR_PATH%" /ResMode /restart /u "%RR_USER%" /p "%RR_PASS%" >> "%LOG_FILE%" 2>&1
goto HATA_CIKIS
