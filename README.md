# Trading System - MT5 + Python

Sistema de trading automatizado en Forex usando Python y MetaTrader 5.

## Setup Inicial

### 1. Instalar MT5

**En Linux (usando Wine):**
```bash
# Instalar Wine
sudo apt install wine64

# Descargar MT5
wget https://download.mql5.com/cdn/web/metaquotes.software.corp/mt5/mt5setup.exe

# Instalar MT5
wine mt5setup.exe
```

**Alternativamente:** Puedes usar una VM con Windows si Wine da problemas.

### 2. Crear entorno virtual Python

```bash
# Instalar python3-venv si no lo tienes
sudo apt install python3.12-venv

# Crear entorno virtual
python3 -m venv venv

# Activar entorno virtual
source venv/bin/activate
```

**Nota**: Debes activar el venv cada vez que abras una nueva terminal:
```bash
source venv/bin/activate
```

### 3. Instalar dependencias

```bash
pip install -r requirements.txt
```

### 4. Configurar credenciales MT5

1. Revisa el email que recibiste de OANDA (o tu broker) con:
   - Login (número de cuenta)
   - Password
   - Server (nombre del servidor, ej: "Oanda-Demo")

2. Configura tus credenciales:
   ```bash
   cp config/.env.example config/.env
   ```

3. Edita `config/.env` y agrega tus credenciales:
   ```
   MT5_LOGIN=12345678
   MT5_PASSWORD=tu_password
   MT5_SERVER=Oanda-Demo
   ```

### 5. Probar conexión

**IMPORTANTE:** MT5 debe estar **instalado Y CORRIENDO** antes de ejecutar el bot.

```bash
# Inicia MT5 primero (con Wine o en Windows)
wine ~/.wine/drive_c/Program\ Files/MetaTrader\ 5/terminal64.exe &

# O si usas VM, inicia MT5 en Windows

# Luego ejecuta el bot
python main.py
```

Esto ejecutará el Simple Monitor EA que:
- Verifica la conexión con MT5
- Muestra el balance de tu cuenta
- Monitorea precios de EURUSD, GBPUSD, USDJPY por ~50 segundos

## Estructura del Proyecto

```
trading/
├── eas/                    # Expert Advisors (estrategias)
│   ├── base_ea.py         # Clase base para todos los EAs
│   └── simple_monitor_ea.py  # EA ejemplo: monitor de precios
├── config/                 # Configuración
│   └── .env.example       # Template de configuración
├── logs/                   # Logs de ejecución
├── data/                   # Datos históricos / cache
├── utils/                  # Utilidades compartidas
├── main.py                # Script principal
└── requirements.txt       # Dependencias Python
```

## Crear un Nuevo EA

1. Crea un archivo en `eas/` (ejemplo: `eas/my_strategy_ea.py`)

2. Hereda de `BaseEA`:

```python
from eas.base_ea import BaseEA
import MetaTrader5 as mt5

class MyStrategyEA(BaseEA):
    def initialize(self):
        # Setup inicial
        pass

    def on_tick(self, symbol, tick):
        # Lógica en cada tick
        # tick contiene: bid, ask, last, volume, time
        pass

    def shutdown(self):
        # Limpieza al cerrar
        pass
```

3. Importa y ejecuta en `main.py`

## Monitoreo

Mientras el bot Python corre, puedes:
- **Ver gráficos en MT5**: Interfaz gráfica completa
- **Operar manualmente**: Desde MT5 directamente
- **Móvil**: App MT5 (iOS/Android) conectada a tu cuenta

El bot Python y MT5 comparten la misma cuenta, así que cualquier operación manual será visible para el bot.

## Troubleshooting

### Error: "MT5 initialize() failed"
- Verifica que MT5 esté **corriendo** (no solo instalado)
- En Linux: revisa que Wine esté funcionando correctamente

### Error: "MT5 login failed"
- Verifica credenciales en `config/.env`
- El nombre del servidor debe ser **exacto** (ej: "Oanda-Demo", no "oanda-demo")
- Prueba loguearte manualmente en MT5 primero

### Error: "No module named 'MetaTrader5'"
- Activa el venv: `source venv/bin/activate`
- Reinstala: `pip install -r requirements.txt`

### MT5 en Linux no funciona con Wine
- Opción 1: Usa una VM liviana con Windows
- Opción 2: Usa VPS con Windows (algunos brokers los ofrecen gratis)

## Próximos Pasos

- Implementar tu primera estrategia real
- Agregar sistema de backtesting con datos históricos de MT5
- Crear logger a archivo
- Agregar gestión de riesgo (stop loss, take profit)
- Implementar notificaciones (email, telegram)
