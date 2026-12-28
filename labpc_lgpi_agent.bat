@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

:: ==============================================================================
:: 1. AYARLAR (SADECE BU BOLUMU KENDI BILGILERINIZE GORE DUZENLEYIN)
:: ==============================================================================
set "DEBUG=true"
set "GLPI_SERVER=http://ODANIZDAKI_PC_ADI:8080/front/inventory.php"
set "RR_USER=administrator"
set "RR_PASS=REBOOT_RESTORE_SIFRENIZ"
set "GLPI_AGENT_URL=https://github.com/glpi-project/glpi-agent/releases/download/1.10/GLPI-Agent-1.10-x64.msi"

set "SCRIPT_DIR=%~dp0"
set "LOG_FILE=%SCRIPT_DIR%GLPI_OtoKurulum_%COMPUTERNAME%.log"
set "MSI_LOG=%SCRIPT_DIR%GLPI_MSI_Install_%COMPUTERNAME%.log"
set "LOCAL_MSI=%SCRIPT_DIR%GLPI-Agent.msi"
set "TEMP_MSI=%TEMP%\GLPI-Agent.msi"
set "INSTALL_MSI="

if /i "%DEBUG%"=="true" (
    echo ================================================== > "%LOG_FILE%"
    echo [%DATE% %TIME%] Kurulum Basladi - PC: %COMPUTERNAME% >> "%LOG_FILE%"
    echo ================================================== >> "%LOG_FILE%"
)

:: ==============================================================================
:: 2. YONETICI YETKISI (ADMIN) KONTROLU
:: ==============================================================================
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Yonetici yetkisi yok! Script yonetici olarak yeniden baslatiliyor...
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
for %%P in (
    "C:\Program Files\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files (x86)\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files\Shield\ShdCmd.exe"
    "C:\Program Files (x86)\Shield\ShdCmd.exe"
) do (
    if exist %%P set "RR_PATH=%%~P"
)

if not defined RR_PATH (
    echo [UYARI] ShdCmd.exe standart yollarda bulunamadi, diskte araniyor...
    if /i "%DEBUG%"=="true" echo [UYARI] ShdCmd.exe standart yollarda yok, arama yapiliyor... >> "%LOG_FILE%"
    for /f "delims=" %%F in ('dir /s /b "C:\Program Files\*ShdCmd*.exe" "C:\Program Files (x86)\*ShdCmd*.exe" 2^>nul') do (
        set "RR_PATH=%%F"
    )
)

if not defined RR_PATH (
    echo [HATA] Reboot Restore Rx Pro (ShdCmd.exe) bulunamadi!
    if /i "%DEBUG%"=="true" echo [HATA] ShdCmd.exe bulunamadi. Islem durduruldu. >> "%LOG_FILE%"
    goto HATA_CIKIS
)
echo [2/6] Reboot Restore Rx Pro bulundu: "%RR_PATH%"
if /i "%DEBUG%"=="true" echo [OK] ShdCmd.exe yolu: %RR_PATH% >> "%LOG_FILE%"

:: ==============================================================================
:: 4. REBOOT RESTORE RX PRO KORUMASINI KAPAT (/protect disable)
:: ==============================================================================
echo [3/6] Reboot Restore Rx Pro korumasi kapatiliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)
if %errorlevel% neq 0 (
    echo [HATA] Koruma kapatilamadi! Kullanici adi/sifre yanlis veya yetki sorunu olabilir.
    if /i "%DEBUG%"=="true" echo [HATA] /protect disable hata kodu: %errorlevel% >> "%LOG_FILE%"
    goto HATA_CIKIS
)
if /i "%DEBUG%"=="true" echo [OK] Reboot Restore Rx Pro korumasi devre disi birakildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 5. GLPI AGENT KURULUM DOSYASINI HAZIRLA (YEREL VEYA INDIRME)
:: ==============================================================================
if exist "%LOCAL_MSI%" (
    echo [4/6] Ayni klasorde yerel GLPI-Agent.msi bulundu, indirime gerek yok.
    set "INSTALL_MSI=%LOCAL_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] Yerel MSI kullanilacak: %LOCAL_MSI% >> "%LOG_FILE%"
) else (
    echo [4/6] GLPI-Agent.msi indiriliyor...
    powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%GLPI_AGENT_URL%' -OutFile '%TEMP_MSI%' -ErrorAction Stop } catch { exit 1 }"
    if %errorlevel% neq 0 (
        echo [HATA] GLPI-Agent.msi indirilemedi! Internet baglantisi veya URL hatali.
        if /i "%DEBUG%"=="true" echo [HATA] Indirme basarisiz. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    if not exist "%TEMP_MSI%" (
        echo [HATA] Indirilen MSI dosyasi bulunamadi.
        if /i "%DEBUG%"=="true" echo [HATA] TEMP_MSI olusturulamadi. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    set "INSTALL_MSI=%TEMP_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] MSI basariyla indirildi. >> "%LOG_FILE%"
)

:: ==============================================================================
:: 6. GLPI AGENT'I SESSIZ KUR VE ILK ENVANTERI GONDER
:: ==============================================================================
echo [5/6] GLPI Agent sessizce kuruluyor...
if /i "%DEBUG%"=="true" (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1 /L*v "%MSI_LOG%"
) else (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1
)
set "MSI_ERR=%errorlevel%"
if %MSI_ERR% neq 0 if %MSI_ERR% neq 3010 (
    echo [HATA] GLPI Agent kurulumu basarisiz! MSI hata kodu: %MSI_ERR%
    if /i "%DEBUG%"=="true" echo [HATA] msiexec hata kodu: %MSI_ERR% >> "%LOG_FILE%"
    goto KORUMAYI_GERI_AC_HATA
)

:: Servisin ayaga kalkmasi ve ilk envanteri gondermesi icin 15 sn bekle
timeout /t 15 /nobreak >nul
sc query "glpi-agent" | find "RUNNING" >nul
if %errorlevel% neq 0 (
    if /i "%DEBUG%"=="true" (
        net start "glpi-agent" >> "%LOG_FILE%" 2>&1
    ) else (
        net start "glpi-agent" >nul 2>&1
    )
)
if /i "%DEBUG%"=="true" echo [OK] GLPI Agent kuruldu ve servis aktif edildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 7. GECICI DOSYALARI VE LOGLARI SNAPSHOT ONCESI TEMIZLE
:: ==============================================================================
echo [6/6] Gecici dosyalar temizleniyor, snapshot aliniyor ve koruma aciliyor...
if exist "%TEMP_MSI%" del /f /q "%TEMP_MSI%" >nul 2>&1
if exist "%MSI_LOG%" del /f /q "%MSI_LOG%" >nul 2>&1
if exist "%LOG_FILE%" del /f /q "%LOG_FILE%" >nul 2>&1

:: ==============================================================================
:: 8. YENI SNAPSHOT AL (/update), KORUMAYI AC (/protect enable) VE REBOOT ET
:: ==============================================================================
"%RR_PATH%" /update /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Snapshot guncellenemedi (/update hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

"%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Koruma tekrar acilamadi (/protect enable hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

echo [TAMAM] Tum islemler basarili! Bilgisayar 10 saniye icinde yeniden baslatilacak...
shutdown /r /t 10 /c "GLPI Agent kurulumu tamamlandi. Sistem yeniden baslatiliyor."
start /b "" cmd /c "timeout /t 2 /nobreak >nul & del /f /q "%~f0" >nul 2>&1"
exit /b 0

:: ==============================================================================
:: HATA DURUMU (FAIL-SAFE): SNAPSHOT ALINMAZ, KORUMA GERI ACILIR, LOG/BAT KALIR
:: ==============================================================================
:KORUMAYI_GERI_AC_HATA
echo [GUVENLIK] Hata olustugu icin Reboot Restore Rx Pro korumasi tekrar aciliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)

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
echo [ISLEM DURDURULDU] Snapshot veya koruma acma adiminda hata olustu. .bat dosyasi SILINMEDI.
pause
exit /b 1@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

:: ==============================================================================
:: 1. AYARLAR (SADECE BU BOLUMU KENDI BILGILERINIZE GORE DUZENLEYIN)
:: ==============================================================================
set "DEBUG=true"
set "GLPI_SERVER=http://ODANIZDAKI_PC_ADI:8080/front/inventory.php"
set "RR_USER=administrator"
set "RR_PASS=REBOOT_RESTORE_SIFRENIZ"
set "GLPI_AGENT_URL=https://github.com/glpi-project/glpi-agent/releases/download/1.10/GLPI-Agent-1.10-x64.msi"

set "SCRIPT_DIR=%~dp0"
set "LOG_FILE=%SCRIPT_DIR%GLPI_OtoKurulum_%COMPUTERNAME%.log"
set "MSI_LOG=%SCRIPT_DIR%GLPI_MSI_Install_%COMPUTERNAME%.log"
set "LOCAL_MSI=%SCRIPT_DIR%GLPI-Agent.msi"
set "TEMP_MSI=%TEMP%\GLPI-Agent.msi"
set "INSTALL_MSI="

if /i "%DEBUG%"=="true" (
    echo ================================================== > "%LOG_FILE%"
    echo [%DATE% %TIME%] Kurulum Basladi - PC: %COMPUTERNAME% >> "%LOG_FILE%"
    echo ================================================== >> "%LOG_FILE%"
)

:: ==============================================================================
:: 2. YONETICI YETKISI (ADMIN) KONTROLU
:: ==============================================================================
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Yonetici yetkisi yok! Script yonetici olarak yeniden baslatiliyor...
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
for %%P in (
    "C:\Program Files\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files (x86)\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files\Shield\ShdCmd.exe"
    "C:\Program Files (x86)\Shield\ShdCmd.exe"
) do (
    if exist %%P set "RR_PATH=%%~P"
)

if not defined RR_PATH (
    echo [UYARI] ShdCmd.exe standart yollarda bulunamadi, diskte araniyor...
    if /i "%DEBUG%"=="true" echo [UYARI] ShdCmd.exe standart yollarda yok, arama yapiliyor... >> "%LOG_FILE%"
    for /f "delims=" %%F in ('dir /s /b "C:\Program Files\*ShdCmd*.exe" "C:\Program Files (x86)\*ShdCmd*.exe" 2^>nul') do (
        set "RR_PATH=%%F"
    )
)

if not defined RR_PATH (
    echo [HATA] Reboot Restore Rx Pro (ShdCmd.exe) bulunamadi!
    if /i "%DEBUG%"=="true" echo [HATA] ShdCmd.exe bulunamadi. Islem durduruldu. >> "%LOG_FILE%"
    goto HATA_CIKIS
)
echo [2/6] Reboot Restore Rx Pro bulundu: "%RR_PATH%"
if /i "%DEBUG%"=="true" echo [OK] ShdCmd.exe yolu: %RR_PATH% >> "%LOG_FILE%"

:: ==============================================================================
:: 4. REBOOT RESTORE RX PRO KORUMASINI KAPAT (/protect disable)
:: ==============================================================================
echo [3/6] Reboot Restore Rx Pro korumasi kapatiliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)
if %errorlevel% neq 0 (
    echo [HATA] Koruma kapatilamadi! Kullanici adi/sifre yanlis veya yetki sorunu olabilir.
    if /i "%DEBUG%"=="true" echo [HATA] /protect disable hata kodu: %errorlevel% >> "%LOG_FILE%"
    goto HATA_CIKIS
)
if /i "%DEBUG%"=="true" echo [OK] Reboot Restore Rx Pro korumasi devre disi birakildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 5. GLPI AGENT KURULUM DOSYASINI HAZIRLA (YEREL VEYA INDIRME)
:: ==============================================================================
if exist "%LOCAL_MSI%" (
    echo [4/6] Ayni klasorde yerel GLPI-Agent.msi bulundu, indirime gerek yok.
    set "INSTALL_MSI=%LOCAL_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] Yerel MSI kullanilacak: %LOCAL_MSI% >> "%LOG_FILE%"
) else (
    echo [4/6] GLPI-Agent.msi indiriliyor...
    powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%GLPI_AGENT_URL%' -OutFile '%TEMP_MSI%' -ErrorAction Stop } catch { exit 1 }"
    if %errorlevel% neq 0 (
        echo [HATA] GLPI-Agent.msi indirilemedi! Internet baglantisi veya URL hatali.
        if /i "%DEBUG%"=="true" echo [HATA] Indirme basarisiz. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    if not exist "%TEMP_MSI%" (
        echo [HATA] Indirilen MSI dosyasi bulunamadi.
        if /i "%DEBUG%"=="true" echo [HATA] TEMP_MSI olusturulamadi. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    set "INSTALL_MSI=%TEMP_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] MSI basariyla indirildi. >> "%LOG_FILE%"
)

:: ==============================================================================
:: 6. GLPI AGENT'I SESSIZ KUR VE ILK ENVANTERI GONDER
:: ==============================================================================
echo [5/6] GLPI Agent sessizce kuruluyor...
if /i "%DEBUG%"=="true" (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1 /L*v "%MSI_LOG%"
) else (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1
)
set "MSI_ERR=%errorlevel%"
if %MSI_ERR% neq 0 if %MSI_ERR% neq 3010 (
    echo [HATA] GLPI Agent kurulumu basarisiz! MSI hata kodu: %MSI_ERR%
    if /i "%DEBUG%"=="true" echo [HATA] msiexec hata kodu: %MSI_ERR% >> "%LOG_FILE%"
    goto KORUMAYI_GERI_AC_HATA
)

:: Servisin ayaga kalkmasi ve ilk envanteri gondermesi icin 15 sn bekle
timeout /t 15 /nobreak >nul
sc query "glpi-agent" | find "RUNNING" >nul
if %errorlevel% neq 0 (
    if /i "%DEBUG%"=="true" (
        net start "glpi-agent" >> "%LOG_FILE%" 2>&1
    ) else (
        net start "glpi-agent" >nul 2>&1
    )
)
if /i "%DEBUG%"=="true" echo [OK] GLPI Agent kuruldu ve servis aktif edildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 7. GECICI DOSYALARI VE LOGLARI SNAPSHOT ONCESI TEMIZLE
:: ==============================================================================
echo [6/6] Gecici dosyalar temizleniyor, snapshot aliniyor ve koruma aciliyor...
if exist "%TEMP_MSI%" del /f /q "%TEMP_MSI%" >nul 2>&1
if exist "%MSI_LOG%" del /f /q "%MSI_LOG%" >nul 2>&1
if exist "%LOG_FILE%" del /f /q "%LOG_FILE%" >nul 2>&1

:: ==============================================================================
:: 8. YENI SNAPSHOT AL (/update), KORUMAYI AC (/protect enable) VE REBOOT ET
:: ==============================================================================
"%RR_PATH%" /update /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Snapshot guncellenemedi (/update hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

"%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Koruma tekrar acilamadi (/protect enable hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

echo [TAMAM] Tum islemler basarili! Bilgisayar 10 saniye icinde yeniden baslatilacak...
shutdown /r /t 10 /c "GLPI Agent kurulumu tamamlandi. Sistem yeniden baslatiliyor."
start /b "" cmd /c "timeout /t 2 /nobreak >nul & del /f /q "%~f0" >nul 2>&1"
exit /b 0

:: ==============================================================================
:: HATA DURUMU (FAIL-SAFE): SNAPSHOT ALINMAZ, KORUMA GERI ACILIR, LOG/BAT KALIR
:: ==============================================================================
:KORUMAYI_GERI_AC_HATA
echo [GUVENLIK] Hata olustugu icin Reboot Restore Rx Pro korumasi tekrar aciliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)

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
echo [ISLEM DURDURULDU] Snapshot veya koruma acma adiminda hata olustu. .bat dosyasi SILINMEDI.
pause
exit /b 1@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

:: ==============================================================================
:: 1. AYARLAR (SADECE BU BOLUMU KENDI BILGILERINIZE GORE DUZENLEYIN)
:: ==============================================================================
set "DEBUG=true"
set "GLPI_SERVER=http://ODANIZDAKI_PC_ADI:8080/front/inventory.php"
set "RR_USER=administrator"
set "RR_PASS=REBOOT_RESTORE_SIFRENIZ"
set "GLPI_AGENT_URL=https://github.com/glpi-project/glpi-agent/releases/download/1.10/GLPI-Agent-1.10-x64.msi"

set "SCRIPT_DIR=%~dp0"
set "LOG_FILE=%SCRIPT_DIR%GLPI_OtoKurulum_%COMPUTERNAME%.log"
set "MSI_LOG=%SCRIPT_DIR%GLPI_MSI_Install_%COMPUTERNAME%.log"
set "LOCAL_MSI=%SCRIPT_DIR%GLPI-Agent.msi"
set "TEMP_MSI=%TEMP%\GLPI-Agent.msi"
set "INSTALL_MSI="

if /i "%DEBUG%"=="true" (
    echo ================================================== > "%LOG_FILE%"
    echo [%DATE% %TIME%] Kurulum Basladi - PC: %COMPUTERNAME% >> "%LOG_FILE%"
    echo ================================================== >> "%LOG_FILE%"
)

:: ==============================================================================
:: 2. YONETICI YETKISI (ADMIN) KONTROLU
:: ==============================================================================
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Yonetici yetkisi yok! Script yonetici olarak yeniden baslatiliyor...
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
for %%P in (
    "C:\Program Files\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files (x86)\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files\Shield\ShdCmd.exe"
    "C:\Program Files (x86)\Shield\ShdCmd.exe"
) do (
    if exist %%P set "RR_PATH=%%~P"
)

if not defined RR_PATH (
    echo [UYARI] ShdCmd.exe standart yollarda bulunamadi, diskte araniyor...
    if /i "%DEBUG%"=="true" echo [UYARI] ShdCmd.exe standart yollarda yok, arama yapiliyor... >> "%LOG_FILE%"
    for /f "delims=" %%F in ('dir /s /b "C:\Program Files\*ShdCmd*.exe" "C:\Program Files (x86)\*ShdCmd*.exe" 2^>nul') do (
        set "RR_PATH=%%F"
    )
)

if not defined RR_PATH (
    echo [HATA] Reboot Restore Rx Pro (ShdCmd.exe) bulunamadi!
    if /i "%DEBUG%"=="true" echo [HATA] ShdCmd.exe bulunamadi. Islem durduruldu. >> "%LOG_FILE%"
    goto HATA_CIKIS
)
echo [2/6] Reboot Restore Rx Pro bulundu: "%RR_PATH%"
if /i "%DEBUG%"=="true" echo [OK] ShdCmd.exe yolu: %RR_PATH% >> "%LOG_FILE%"

:: ==============================================================================
:: 4. REBOOT RESTORE RX PRO KORUMASINI KAPAT (/protect disable)
:: ==============================================================================
echo [3/6] Reboot Restore Rx Pro korumasi kapatiliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)
if %errorlevel% neq 0 (
    echo [HATA] Koruma kapatilamadi! Kullanici adi/sifre yanlis veya yetki sorunu olabilir.
    if /i "%DEBUG%"=="true" echo [HATA] /protect disable hata kodu: %errorlevel% >> "%LOG_FILE%"
    goto HATA_CIKIS
)
if /i "%DEBUG%"=="true" echo [OK] Reboot Restore Rx Pro korumasi devre disi birakildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 5. GLPI AGENT KURULUM DOSYASINI HAZIRLA (YEREL VEYA INDIRME)
:: ==============================================================================
if exist "%LOCAL_MSI%" (
    echo [4/6] Ayni klasorde yerel GLPI-Agent.msi bulundu, indirime gerek yok.
    set "INSTALL_MSI=%LOCAL_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] Yerel MSI kullanilacak: %LOCAL_MSI% >> "%LOG_FILE%"
) else (
    echo [4/6] GLPI-Agent.msi indiriliyor...
    powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%GLPI_AGENT_URL%' -OutFile '%TEMP_MSI%' -ErrorAction Stop } catch { exit 1 }"
    if %errorlevel% neq 0 (
        echo [HATA] GLPI-Agent.msi indirilemedi! Internet baglantisi veya URL hatali.
        if /i "%DEBUG%"=="true" echo [HATA] Indirme basarisiz. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    if not exist "%TEMP_MSI%" (
        echo [HATA] Indirilen MSI dosyasi bulunamadi.
        if /i "%DEBUG%"=="true" echo [HATA] TEMP_MSI olusturulamadi. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    set "INSTALL_MSI=%TEMP_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] MSI basariyla indirildi. >> "%LOG_FILE%"
)

:: ==============================================================================
:: 6. GLPI AGENT'I SESSIZ KUR VE ILK ENVANTERI GONDER
:: ==============================================================================
echo [5/6] GLPI Agent sessizce kuruluyor...
if /i "%DEBUG%"=="true" (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1 /L*v "%MSI_LOG%"
) else (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1
)
set "MSI_ERR=%errorlevel%"
if %MSI_ERR% neq 0 if %MSI_ERR% neq 3010 (
    echo [HATA] GLPI Agent kurulumu basarisiz! MSI hata kodu: %MSI_ERR%
    if /i "%DEBUG%"=="true" echo [HATA] msiexec hata kodu: %MSI_ERR% >> "%LOG_FILE%"
    goto KORUMAYI_GERI_AC_HATA
)

:: Servisin ayaga kalkmasi ve ilk envanteri gondermesi icin 15 sn bekle
timeout /t 15 /nobreak >nul
sc query "glpi-agent" | find "RUNNING" >nul
if %errorlevel% neq 0 (
    if /i "%DEBUG%"=="true" (
        net start "glpi-agent" >> "%LOG_FILE%" 2>&1
    ) else (
        net start "glpi-agent" >nul 2>&1
    )
)
if /i "%DEBUG%"=="true" echo [OK] GLPI Agent kuruldu ve servis aktif edildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 7. GECICI DOSYALARI VE LOGLARI SNAPSHOT ONCESI TEMIZLE
:: ==============================================================================
echo [6/6] Gecici dosyalar temizleniyor, snapshot aliniyor ve koruma aciliyor...
if exist "%TEMP_MSI%" del /f /q "%TEMP_MSI%" >nul 2>&1
if exist "%MSI_LOG%" del /f /q "%MSI_LOG%" >nul 2>&1
if exist "%LOG_FILE%" del /f /q "%LOG_FILE%" >nul 2>&1

:: ==============================================================================
:: 8. YENI SNAPSHOT AL (/update), KORUMAYI AC (/protect enable) VE REBOOT ET
:: ==============================================================================
"%RR_PATH%" /update /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Snapshot guncellenemedi (/update hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

"%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Koruma tekrar acilamadi (/protect enable hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

echo [TAMAM] Tum islemler basarili! Bilgisayar 10 saniye icinde yeniden baslatilacak...
shutdown /r /t 10 /c "GLPI Agent kurulumu tamamlandi. Sistem yeniden baslatiliyor."
start /b "" cmd /c "timeout /t 2 /nobreak >nul & del /f /q "%~f0" >nul 2>&1"
exit /b 0

:: ==============================================================================
:: HATA DURUMU (FAIL-SAFE): SNAPSHOT ALINMAZ, KORUMA GERI ACILIR, LOG/BAT KALIR
:: ==============================================================================
:KORUMAYI_GERI_AC_HATA
echo [GUVENLIK] Hata olustugu icin Reboot Restore Rx Pro korumasi tekrar aciliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)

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
echo [ISLEM DURDURULDU] Snapshot veya koruma acma adiminda hata olustu. .bat dosyasi SILINMEDI.
pause
exit /b 1@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

:: ==============================================================================
:: 1. AYARLAR (SADECE BU BOLUMU KENDI BILGILERINIZE GORE DUZENLEYIN)
:: ==============================================================================
set "DEBUG=true"
set "GLPI_SERVER=http://ODANIZDAKI_PC_ADI:8080/front/inventory.php"
set "RR_USER=administrator"
set "RR_PASS=REBOOT_RESTORE_SIFRENIZ"
set "GLPI_AGENT_URL=https://github.com/glpi-project/glpi-agent/releases/download/1.10/GLPI-Agent-1.10-x64.msi"

set "SCRIPT_DIR=%~dp0"
set "LOG_FILE=%SCRIPT_DIR%GLPI_OtoKurulum_%COMPUTERNAME%.log"
set "MSI_LOG=%SCRIPT_DIR%GLPI_MSI_Install_%COMPUTERNAME%.log"
set "LOCAL_MSI=%SCRIPT_DIR%GLPI-Agent.msi"
set "TEMP_MSI=%TEMP%\GLPI-Agent.msi"
set "INSTALL_MSI="

if /i "%DEBUG%"=="true" (
    echo ================================================== > "%LOG_FILE%"
    echo [%DATE% %TIME%] Kurulum Basladi - PC: %COMPUTERNAME% >> "%LOG_FILE%"
    echo ================================================== >> "%LOG_FILE%"
)

:: ==============================================================================
:: 2. YONETICI YETKISI (ADMIN) KONTROLU
:: ==============================================================================
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Yonetici yetkisi yok! Script yonetici olarak yeniden baslatiliyor...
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
for %%P in (
    "C:\Program Files\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files (x86)\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files\Shield\ShdCmd.exe"
    "C:\Program Files (x86)\Shield\ShdCmd.exe"
) do (
    if exist %%P set "RR_PATH=%%~P"
)

if not defined RR_PATH (
    echo [UYARI] ShdCmd.exe standart yollarda bulunamadi, diskte araniyor...
    if /i "%DEBUG%"=="true" echo [UYARI] ShdCmd.exe standart yollarda yok, arama yapiliyor... >> "%LOG_FILE%"
    for /f "delims=" %%F in ('dir /s /b "C:\Program Files\*ShdCmd*.exe" "C:\Program Files (x86)\*ShdCmd*.exe" 2^>nul') do (
        set "RR_PATH=%%F"
    )
)

if not defined RR_PATH (
    echo [HATA] Reboot Restore Rx Pro (ShdCmd.exe) bulunamadi!
    if /i "%DEBUG%"=="true" echo [HATA] ShdCmd.exe bulunamadi. Islem durduruldu. >> "%LOG_FILE%"
    goto HATA_CIKIS
)
echo [2/6] Reboot Restore Rx Pro bulundu: "%RR_PATH%"
if /i "%DEBUG%"=="true" echo [OK] ShdCmd.exe yolu: %RR_PATH% >> "%LOG_FILE%"

:: ==============================================================================
:: 4. REBOOT RESTORE RX PRO KORUMASINI KAPAT (/protect disable)
:: ==============================================================================
echo [3/6] Reboot Restore Rx Pro korumasi kapatiliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)
if %errorlevel% neq 0 (
    echo [HATA] Koruma kapatilamadi! Kullanici adi/sifre yanlis veya yetki sorunu olabilir.
    if /i "%DEBUG%"=="true" echo [HATA] /protect disable hata kodu: %errorlevel% >> "%LOG_FILE%"
    goto HATA_CIKIS
)
if /i "%DEBUG%"=="true" echo [OK] Reboot Restore Rx Pro korumasi devre disi birakildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 5. GLPI AGENT KURULUM DOSYASINI HAZIRLA (YEREL VEYA INDIRME)
:: ==============================================================================
if exist "%LOCAL_MSI%" (
    echo [4/6] Ayni klasorde yerel GLPI-Agent.msi bulundu, indirime gerek yok.
    set "INSTALL_MSI=%LOCAL_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] Yerel MSI kullanilacak: %LOCAL_MSI% >> "%LOG_FILE%"
) else (
    echo [4/6] GLPI-Agent.msi indiriliyor...
    powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%GLPI_AGENT_URL%' -OutFile '%TEMP_MSI%' -ErrorAction Stop } catch { exit 1 }"
    if %errorlevel% neq 0 (
        echo [HATA] GLPI-Agent.msi indirilemedi! Internet baglantisi veya URL hatali.
        if /i "%DEBUG%"=="true" echo [HATA] Indirme basarisiz. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    if not exist "%TEMP_MSI%" (
        echo [HATA] Indirilen MSI dosyasi bulunamadi.
        if /i "%DEBUG%"=="true" echo [HATA] TEMP_MSI olusturulamadi. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    set "INSTALL_MSI=%TEMP_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] MSI basariyla indirildi. >> "%LOG_FILE%"
)

:: ==============================================================================
:: 6. GLPI AGENT'I SESSIZ KUR VE ILK ENVANTERI GONDER
:: ==============================================================================
echo [5/6] GLPI Agent sessizce kuruluyor...
if /i "%DEBUG%"=="true" (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1 /L*v "%MSI_LOG%"
) else (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1
)
set "MSI_ERR=%errorlevel%"
if %MSI_ERR% neq 0 if %MSI_ERR% neq 3010 (
    echo [HATA] GLPI Agent kurulumu basarisiz! MSI hata kodu: %MSI_ERR%
    if /i "%DEBUG%"=="true" echo [HATA] msiexec hata kodu: %MSI_ERR% >> "%LOG_FILE%"
    goto KORUMAYI_GERI_AC_HATA
)

:: Servisin ayaga kalkmasi ve ilk envanteri gondermesi icin 15 sn bekle
timeout /t 15 /nobreak >nul
sc query "glpi-agent" | find "RUNNING" >nul
if %errorlevel% neq 0 (
    if /i "%DEBUG%"=="true" (
        net start "glpi-agent" >> "%LOG_FILE%" 2>&1
    ) else (
        net start "glpi-agent" >nul 2>&1
    )
)
if /i "%DEBUG%"=="true" echo [OK] GLPI Agent kuruldu ve servis aktif edildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 7. GECICI DOSYALARI VE LOGLARI SNAPSHOT ONCESI TEMIZLE
:: ==============================================================================
echo [6/6] Gecici dosyalar temizleniyor, snapshot aliniyor ve koruma aciliyor...
if exist "%TEMP_MSI%" del /f /q "%TEMP_MSI%" >nul 2>&1
if exist "%MSI_LOG%" del /f /q "%MSI_LOG%" >nul 2>&1
if exist "%LOG_FILE%" del /f /q "%LOG_FILE%" >nul 2>&1

:: ==============================================================================
:: 8. YENI SNAPSHOT AL (/update), KORUMAYI AC (/protect enable) VE REBOOT ET
:: ==============================================================================
"%RR_PATH%" /update /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Snapshot guncellenemedi (/update hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

"%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Koruma tekrar acilamadi (/protect enable hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

echo [TAMAM] Tum islemler basarili! Bilgisayar 10 saniye icinde yeniden baslatilacak...
shutdown /r /t 10 /c "GLPI Agent kurulumu tamamlandi. Sistem yeniden baslatiliyor."
start /b "" cmd /c "timeout /t 2 /nobreak >nul & del /f /q "%~f0" >nul 2>&1"
exit /b 0

:: ==============================================================================
:: HATA DURUMU (FAIL-SAFE): SNAPSHOT ALINMAZ, KORUMA GERI ACILIR, LOG/BAT KALIR
:: ==============================================================================
:KORUMAYI_GERI_AC_HATA
echo [GUVENLIK] Hata olustugu icin Reboot Restore Rx Pro korumasi tekrar aciliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)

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
echo [ISLEM DURDURULDU] Snapshot veya koruma acma adiminda hata olustu. .bat dosyasi SILINMEDI.
pause
exit /b 1@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

:: ==============================================================================
:: 1. AYARLAR (SADECE BU BOLUMU KENDI BILGILERINIZE GORE DUZENLEYIN)
:: ==============================================================================
set "DEBUG=true"
set "GLPI_SERVER=http://ODANIZDAKI_PC_ADI:8080/front/inventory.php"
set "RR_USER=administrator"
set "RR_PASS=REBOOT_RESTORE_SIFRENIZ"
set "GLPI_AGENT_URL=https://github.com/glpi-project/glpi-agent/releases/download/1.10/GLPI-Agent-1.10-x64.msi"

set "SCRIPT_DIR=%~dp0"
set "LOG_FILE=%SCRIPT_DIR%GLPI_OtoKurulum_%COMPUTERNAME%.log"
set "MSI_LOG=%SCRIPT_DIR%GLPI_MSI_Install_%COMPUTERNAME%.log"
set "LOCAL_MSI=%SCRIPT_DIR%GLPI-Agent.msi"
set "TEMP_MSI=%TEMP%\GLPI-Agent.msi"
set "INSTALL_MSI="

if /i "%DEBUG%"=="true" (
    echo ================================================== > "%LOG_FILE%"
    echo [%DATE% %TIME%] Kurulum Basladi - PC: %COMPUTERNAME% >> "%LOG_FILE%"
    echo ================================================== >> "%LOG_FILE%"
)

:: ==============================================================================
:: 2. YONETICI YETKISI (ADMIN) KONTROLU
:: ==============================================================================
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Yonetici yetkisi yok! Script yonetici olarak yeniden baslatiliyor...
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
for %%P in (
    "C:\Program Files\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files (x86)\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files\Shield\ShdCmd.exe"
    "C:\Program Files (x86)\Shield\ShdCmd.exe"
) do (
    if exist %%P set "RR_PATH=%%~P"
)

if not defined RR_PATH (
    echo [UYARI] ShdCmd.exe standart yollarda bulunamadi, diskte araniyor...
    if /i "%DEBUG%"=="true" echo [UYARI] ShdCmd.exe standart yollarda yok, arama yapiliyor... >> "%LOG_FILE%"
    for /f "delims=" %%F in ('dir /s /b "C:\Program Files\*ShdCmd*.exe" "C:\Program Files (x86)\*ShdCmd*.exe" 2^>nul') do (
        set "RR_PATH=%%F"
    )
)

if not defined RR_PATH (
    echo [HATA] Reboot Restore Rx Pro (ShdCmd.exe) bulunamadi!
    if /i "%DEBUG%"=="true" echo [HATA] ShdCmd.exe bulunamadi. Islem durduruldu. >> "%LOG_FILE%"
    goto HATA_CIKIS
)
echo [2/6] Reboot Restore Rx Pro bulundu: "%RR_PATH%"
if /i "%DEBUG%"=="true" echo [OK] ShdCmd.exe yolu: %RR_PATH% >> "%LOG_FILE%"

:: ==============================================================================
:: 4. REBOOT RESTORE RX PRO KORUMASINI KAPAT (/protect disable)
:: ==============================================================================
echo [3/6] Reboot Restore Rx Pro korumasi kapatiliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)
if %errorlevel% neq 0 (
    echo [HATA] Koruma kapatilamadi! Kullanici adi/sifre yanlis veya yetki sorunu olabilir.
    if /i "%DEBUG%"=="true" echo [HATA] /protect disable hata kodu: %errorlevel% >> "%LOG_FILE%"
    goto HATA_CIKIS
)
if /i "%DEBUG%"=="true" echo [OK] Reboot Restore Rx Pro korumasi devre disi birakildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 5. GLPI AGENT KURULUM DOSYASINI HAZIRLA (YEREL VEYA INDIRME)
:: ==============================================================================
if exist "%LOCAL_MSI%" (
    echo [4/6] Ayni klasorde yerel GLPI-Agent.msi bulundu, indirime gerek yok.
    set "INSTALL_MSI=%LOCAL_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] Yerel MSI kullanilacak: %LOCAL_MSI% >> "%LOG_FILE%"
) else (
    echo [4/6] GLPI-Agent.msi indiriliyor...
    powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%GLPI_AGENT_URL%' -OutFile '%TEMP_MSI%' -ErrorAction Stop } catch { exit 1 }"
    if %errorlevel% neq 0 (
        echo [HATA] GLPI-Agent.msi indirilemedi! Internet baglantisi veya URL hatali.
        if /i "%DEBUG%"=="true" echo [HATA] Indirme basarisiz. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    if not exist "%TEMP_MSI%" (
        echo [HATA] Indirilen MSI dosyasi bulunamadi.
        if /i "%DEBUG%"=="true" echo [HATA] TEMP_MSI olusturulamadi. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    set "INSTALL_MSI=%TEMP_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] MSI basariyla indirildi. >> "%LOG_FILE%"
)

:: ==============================================================================
:: 6. GLPI AGENT'I SESSIZ KUR VE ILK ENVANTERI GONDER
:: ==============================================================================
echo [5/6] GLPI Agent sessizce kuruluyor...
if /i "%DEBUG%"=="true" (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1 /L*v "%MSI_LOG%"
) else (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1
)
set "MSI_ERR=%errorlevel%"
if %MSI_ERR% neq 0 if %MSI_ERR% neq 3010 (
    echo [HATA] GLPI Agent kurulumu basarisiz! MSI hata kodu: %MSI_ERR%
    if /i "%DEBUG%"=="true" echo [HATA] msiexec hata kodu: %MSI_ERR% >> "%LOG_FILE%"
    goto KORUMAYI_GERI_AC_HATA
)

:: Servisin ayaga kalkmasi ve ilk envanteri gondermesi icin 15 sn bekle
timeout /t 15 /nobreak >nul
sc query "glpi-agent" | find "RUNNING" >nul
if %errorlevel% neq 0 (
    if /i "%DEBUG%"=="true" (
        net start "glpi-agent" >> "%LOG_FILE%" 2>&1
    ) else (
        net start "glpi-agent" >nul 2>&1
    )
)
if /i "%DEBUG%"=="true" echo [OK] GLPI Agent kuruldu ve servis aktif edildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 7. GECICI DOSYALARI VE LOGLARI SNAPSHOT ONCESI TEMIZLE
:: ==============================================================================
echo [6/6] Gecici dosyalar temizleniyor, snapshot aliniyor ve koruma aciliyor...
if exist "%TEMP_MSI%" del /f /q "%TEMP_MSI%" >nul 2>&1
if exist "%MSI_LOG%" del /f /q "%MSI_LOG%" >nul 2>&1
if exist "%LOG_FILE%" del /f /q "%LOG_FILE%" >nul 2>&1

:: ==============================================================================
:: 8. YENI SNAPSHOT AL (/update), KORUMAYI AC (/protect enable) VE REBOOT ET
:: ==============================================================================
"%RR_PATH%" /update /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Snapshot guncellenemedi (/update hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

"%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Koruma tekrar acilamadi (/protect enable hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

echo [TAMAM] Tum islemler basarili! Bilgisayar 10 saniye icinde yeniden baslatilacak...
shutdown /r /t 10 /c "GLPI Agent kurulumu tamamlandi. Sistem yeniden baslatiliyor."
start /b "" cmd /c "timeout /t 2 /nobreak >nul & del /f /q "%~f0" >nul 2>&1"
exit /b 0

:: ==============================================================================
:: HATA DURUMU (FAIL-SAFE): SNAPSHOT ALINMAZ, KORUMA GERI ACILIR, LOG/BAT KALIR
:: ==============================================================================
:KORUMAYI_GERI_AC_HATA
echo [GUVENLIK] Hata olustugu icin Reboot Restore Rx Pro korumasi tekrar aciliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)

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
echo [ISLEM DURDURULDU] Snapshot veya koruma acma adiminda hata olustu. .bat dosyasi SILINMEDI.
pause
exit /b 1@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

:: ==============================================================================
:: 1. AYARLAR (SADECE BU BOLUMU KENDI BILGILERINIZE GORE DUZENLEYIN)
:: ==============================================================================
set "DEBUG=true"
set "GLPI_SERVER=http://ODANIZDAKI_PC_ADI:8080/front/inventory.php"
set "RR_USER=administrator"
set "RR_PASS=REBOOT_RESTORE_SIFRENIZ"
set "GLPI_AGENT_URL=https://github.com/glpi-project/glpi-agent/releases/download/1.10/GLPI-Agent-1.10-x64.msi"

set "SCRIPT_DIR=%~dp0"
set "LOG_FILE=%SCRIPT_DIR%GLPI_OtoKurulum_%COMPUTERNAME%.log"
set "MSI_LOG=%SCRIPT_DIR%GLPI_MSI_Install_%COMPUTERNAME%.log"
set "LOCAL_MSI=%SCRIPT_DIR%GLPI-Agent.msi"
set "TEMP_MSI=%TEMP%\GLPI-Agent.msi"
set "INSTALL_MSI="

if /i "%DEBUG%"=="true" (
    echo ================================================== > "%LOG_FILE%"
    echo [%DATE% %TIME%] Kurulum Basladi - PC: %COMPUTERNAME% >> "%LOG_FILE%"
    echo ================================================== >> "%LOG_FILE%"
)

:: ==============================================================================
:: 2. YONETICI YETKISI (ADMIN) KONTROLU
:: ==============================================================================
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Yonetici yetkisi yok! Script yonetici olarak yeniden baslatiliyor...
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
for %%P in (
    "C:\Program Files\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files (x86)\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe"
    "C:\Program Files\Shield\ShdCmd.exe"
    "C:\Program Files (x86)\Shield\ShdCmd.exe"
) do (
    if exist %%P set "RR_PATH=%%~P"
)

if not defined RR_PATH (
    echo [UYARI] ShdCmd.exe standart yollarda bulunamadi, diskte araniyor...
    if /i "%DEBUG%"=="true" echo [UYARI] ShdCmd.exe standart yollarda yok, arama yapiliyor... >> "%LOG_FILE%"
    for /f "delims=" %%F in ('dir /s /b "C:\Program Files\*ShdCmd*.exe" "C:\Program Files (x86)\*ShdCmd*.exe" 2^>nul') do (
        set "RR_PATH=%%F"
    )
)

if not defined RR_PATH (
    echo [HATA] Reboot Restore Rx Pro (ShdCmd.exe) bulunamadi!
    if /i "%DEBUG%"=="true" echo [HATA] ShdCmd.exe bulunamadi. Islem durduruldu. >> "%LOG_FILE%"
    goto HATA_CIKIS
)
echo [2/6] Reboot Restore Rx Pro bulundu: "%RR_PATH%"
if /i "%DEBUG%"=="true" echo [OK] ShdCmd.exe yolu: %RR_PATH% >> "%LOG_FILE%"

:: ==============================================================================
:: 4. REBOOT RESTORE RX PRO KORUMASINI KAPAT (/protect disable)
:: ==============================================================================
echo [3/6] Reboot Restore Rx Pro korumasi kapatiliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect disable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)
if %errorlevel% neq 0 (
    echo [HATA] Koruma kapatilamadi! Kullanici adi/sifre yanlis veya yetki sorunu olabilir.
    if /i "%DEBUG%"=="true" echo [HATA] /protect disable hata kodu: %errorlevel% >> "%LOG_FILE%"
    goto HATA_CIKIS
)
if /i "%DEBUG%"=="true" echo [OK] Reboot Restore Rx Pro korumasi devre disi birakildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 5. GLPI AGENT KURULUM DOSYASINI HAZIRLA (YEREL VEYA INDIRME)
:: ==============================================================================
if exist "%LOCAL_MSI%" (
    echo [4/6] Ayni klasorde yerel GLPI-Agent.msi bulundu, indirime gerek yok.
    set "INSTALL_MSI=%LOCAL_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] Yerel MSI kullanilacak: %LOCAL_MSI% >> "%LOG_FILE%"
) else (
    echo [4/6] GLPI-Agent.msi indiriliyor...
    powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%GLPI_AGENT_URL%' -OutFile '%TEMP_MSI%' -ErrorAction Stop } catch { exit 1 }"
    if %errorlevel% neq 0 (
        echo [HATA] GLPI-Agent.msi indirilemedi! Internet baglantisi veya URL hatali.
        if /i "%DEBUG%"=="true" echo [HATA] Indirme basarisiz. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    if not exist "%TEMP_MSI%" (
        echo [HATA] Indirilen MSI dosyasi bulunamadi.
        if /i "%DEBUG%"=="true" echo [HATA] TEMP_MSI olusturulamadi. >> "%LOG_FILE%"
        goto KORUMAYI_GERI_AC_HATA
    )
    set "INSTALL_MSI=%TEMP_MSI%"
    if /i "%DEBUG%"=="true" echo [OK] MSI basariyla indirildi. >> "%LOG_FILE%"
)

:: ==============================================================================
:: 6. GLPI AGENT'I SESSIZ KUR VE ILK ENVANTERI GONDER
:: ==============================================================================
echo [5/6] GLPI Agent sessizce kuruluyor...
if /i "%DEBUG%"=="true" (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1 /L*v "%MSI_LOG%"
) else (
    msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1
)
set "MSI_ERR=%errorlevel%"
if %MSI_ERR% neq 0 if %MSI_ERR% neq 3010 (
    echo [HATA] GLPI Agent kurulumu basarisiz! MSI hata kodu: %MSI_ERR%
    if /i "%DEBUG%"=="true" echo [HATA] msiexec hata kodu: %MSI_ERR% >> "%LOG_FILE%"
    goto KORUMAYI_GERI_AC_HATA
)

:: Servisin ayaga kalkmasi ve ilk envanteri gondermesi icin 15 sn bekle
timeout /t 15 /nobreak >nul
sc query "glpi-agent" | find "RUNNING" >nul
if %errorlevel% neq 0 (
    if /i "%DEBUG%"=="true" (
        net start "glpi-agent" >> "%LOG_FILE%" 2>&1
    ) else (
        net start "glpi-agent" >nul 2>&1
    )
)
if /i "%DEBUG%"=="true" echo [OK] GLPI Agent kuruldu ve servis aktif edildi. >> "%LOG_FILE%"

:: ==============================================================================
:: 7. GECICI DOSYALARI VE LOGLARI SNAPSHOT ONCESI TEMIZLE
:: ==============================================================================
echo [6/6] Gecici dosyalar temizleniyor, snapshot aliniyor ve koruma aciliyor...
if exist "%TEMP_MSI%" del /f /q "%TEMP_MSI%" >nul 2>&1
if exist "%MSI_LOG%" del /f /q "%MSI_LOG%" >nul 2>&1
if exist "%LOG_FILE%" del /f /q "%LOG_FILE%" >nul 2>&1

:: ==============================================================================
:: 8. YENI SNAPSHOT AL (/update), KORUMAYI AC (/protect enable) VE REBOOT ET
:: ==============================================================================
"%RR_PATH%" /update /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Snapshot guncellenemedi (/update hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

"%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
if %errorlevel% neq 0 (
    echo [HATA] Koruma tekrar acilamadi (/protect enable hata kodu: %errorlevel%)!
    goto HATA_CIKIS_REBOOT_YOK
)

echo [TAMAM] Tum islemler basarili! Bilgisayar 10 saniye icinde yeniden baslatilacak...
shutdown /r /t 10 /c "GLPI Agent kurulumu tamamlandi. Sistem yeniden baslatiliyor."
start /b "" cmd /c "timeout /t 2 /nobreak >nul & del /f /q "%~f0" >nul 2>&1"
exit /b 0

:: ==============================================================================
:: HATA DURUMU (FAIL-SAFE): SNAPSHOT ALINMAZ, KORUMA GERI ACILIR, LOG/BAT KALIR
:: ==============================================================================
:KORUMAYI_GERI_AC_HATA
echo [GUVENLIK] Hata olustugu icin Reboot Restore Rx Pro korumasi tekrar aciliyor...
if /i "%DEBUG%"=="true" (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >> "%LOG_FILE%" 2>&1
) else (
    "%RR_PATH%" /protect enable /u %RR_USER% /p %RR_PASS% >nul 2>&1
)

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
echo [ISLEM DURDURULDU] Snapshot veya koruma acma adiminda hata olustu. .bat dosyasi SILINMEDI.
pause
exit /b 1