# TIA Portal V19 - Instalador Automatizado (Windows)

Script idempotente en PowerShell para preparar dependencias e instalar **TIA Portal V19** y **S7-PLCSIM V19** en español e inglés usando tus archivos alojados en Google Drive privado (`rclone`).

## Uso rápido

Abre **PowerShell como administrador** y ejecuta:

```powershell
irm https://raw.githubusercontent.com/mhm128/tia-portal-v19-setup/main/install-tia19.ps1 | iex
```

Si Windows solicita reiniciar tras activar `.NET 3.5` / `IIS` o tras instalar TIA Portal V19, reinicia el equipo y vuelve a ejecutar el mismo comando para continuar con la fase siguiente.

## Estructura esperada en Google Drive

- `Tia_Portal.19/Tia V19.zip` — Paquete de instalación.
- `TIA_Portal_V19_Auto/sxs/` *(opcional)* — Carpeta `sources\sxs` de Windows 11 para activar `.NET 3.5` sin internet.
- `TIA_Portal_V19_Auto/Licenses/` *(opcional)* — Licencias oficiales de Siemens para copiar a `C:\AX NF ZZ`.
