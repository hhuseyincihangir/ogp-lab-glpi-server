@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

:: =============================================================================
:: REBOOT RESTORE KAPATMA ARACI - yalnizca Restore on Demand moduna alir
:: Kullanim: degisiklik oncesi calistirin, sonra RebootRestore_NewBaseline.bat
:: ve RebootRestore_Ac.bat ile kapatin. Baseline gecmisine dokunmaz.
:: Parola: ayni klasordeki rr.env dosyasindan okunur, yoksa asagidaki degerler.
:: =============================================================================
:: NOT: Ayni klasorde rr.env varsa RR_USER ve RR_PASS degerleri rr.env dosyasindaki
:: degerlerle degistirilir. rr.env yoksa asagidaki varsayilanlar kullanilir.
set "RR_USER=administrator"
set "RR_PASS=REBOOT_RESTORE_SIFRENIZ"

set "SCRIPT_DIR=%~dp0"
set "LOG_FILE=%SCRIPT_DIR%RebootRestore_Kapat_%COMPUTERNAME%.log"
set "RR_PATH="
set "RC=0"

set "RR_ENV_FILE=%SCRIPT_DIR%rr.env"
if exist "%RR_ENV_FILE%" goto :rr_env_load
goto :rr_env_done
:rr_env_load
for /f "usebackq tokens=1,* delims==" %%a in ("%RR_ENV_FILE%") do (
    if /i "%%a"=="RR_USER" set "RR_USER=%%b"
    if /i "%%a"=="RR_PASS" set "RR_PASS=%%b"
)
:rr_env_done

> "%LOG_FILE%" echo ==================================================
>>"%LOG_FILE%" echo [%DATE% %TIME%] Reboot Restore Kapatma Basladi - PC: %COMPUTERNAME%
>>"%LOG_FILE%" echo ==================================================

:: =============================================================================
:: YONETICI YETKISI KONTROLU
:: =============================================================================
net session >nul 2>&1
set "RC=%ERRORLEVEL%"
if !RC! neq 0 (
    echo [HATA] Yonetici yetkisi yok^! Script yonetici olarak yeniden baslatiliyor...
    echo [HATA] Yonetici yetkisi yok, UAC istendi.>>"%LOG_FILE%"
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b 1
)
echo [OK] Yonetici yetkisi dogrulandi.
echo [OK] Yonetici yetkisi dogrulandi.>>"%LOG_FILE%"

:: =============================================================================
:: ShdCmd.exe YOLUNU BUL
:: =============================================================================
for %%P in ("C:\Program Files\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe" "C:\Program Files (x86)\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe" "C:\Program Files\Shield\ShdCmd.exe" "C:\Program Files (x86)\Shield\ShdCmd.exe") do if exist %%P set "RR_PATH=%%~P"
if defined RR_PATH goto :rr_found
echo [UYARI] ShdCmd.exe standart yollarda bulunamadi, diskte araniyor...
echo [UYARI] ShdCmd.exe standart yollarda yok, arama yapiliyor...>>"%LOG_FILE%"
for /f "delims=" %%F in ('dir /s /b "C:\Program Files\*ShdCmd*.exe" "C:\Program Files (x86)\*ShdCmd*.exe" 2^>nul') do set "RR_PATH=%%F"
:rr_found
if not defined RR_PATH goto :rr_missing
echo [OK] ShdCmd.exe bulundu: "%RR_PATH%"
echo [OK] ShdCmd.exe yolu: %RR_PATH%>>"%LOG_FILE%"

:: =============================================================================
:: RESTORE ON DEMAND MODUNA AL
:: =============================================================================
echo [ADIM] Restore on Demand etkinlestiriliyor...
"%RR_PATH%" /ResMode /disable /u "%RR_USER%" /p "%RR_PASS%" >>"%LOG_FILE%" 2>&1
set "RC=%ERRORLEVEL%"
if !RC! neq 0 goto :kapat_fail
"%RR_PATH%" /ResMode /show /u "%RR_USER%" /p "%RR_PASS%" >>"%LOG_FILE%" 2>&1
echo.
echo [OK] Restore on Demand aktif. Degisiklikler geri alinmadan kalici.
echo [OK] Restore on Demand aktif.>>"%LOG_FILE%"
echo Kapatmak icin bir tusa basin...
pause
exit /b 0

:kapat_fail
echo [HATA] Restore on Demand etkinlestirilemedi, hata kodu: !RC!
echo [HATA] Kapatma basarisiz, hata kodu: !RC!>>"%LOG_FILE%"
echo Kullanici adi veya sifre yanlis olabilir. rr.env dosyasini kontrol edin.
goto :fail_end

:rr_missing
echo [HATA] Reboot Restore Rx Pro ^(ShdCmd.exe^) bulunamadi^!
echo [HATA] ShdCmd.exe bulunamadi.>>"%LOG_FILE%"
goto :fail_end

:fail_end
echo Log dosyasi: %LOG_FILE%
pause
exit /b 1
