# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Automated Forex trading system using Python and MetaTrader 5. The project is developed on Linux, uses MT5 Python API for automated trading execution, with manual oversight available through MT5 desktop and mobile applications.

## Technology Stack

- **Platform**: Linux (MT5 runs via Wine or VM)
- **Language**: Python 3.x
- **Broker**: OANDA (via MetaTrader 5)
- **API**: MetaTrader5 Python library
- **Trading**: Automated via Python bot + manual intervention through MT5 apps
- **Markets**: Forex (primary focus)

## Development Commands

Setup and run commands:
```bash
# Install MT5 (one time)
sudo apt install wine64
wget https://download.mql5.com/cdn/web/metaquotes.software.corp/mt5/mt5setup.exe
wine mt5setup.exe

# Create virtual environment (first time only)
python3 -m venv venv

# Activate virtual environment (every time)
source venv/bin/activate

# Install dependencies (first time, or when requirements change)
pip install -r requirements.txt

# Setup configuration (first time only)
cp config/.env.example config/.env
# Then edit config/.env with your MT5 credentials (login, password, server)

# Start MT5 first (must be running!)
wine ~/.wine/drive_c/Program\ Files/MetaTrader\ 5/terminal64.exe &

# Run the simple monitor EA (test connection)
python main.py

# Run a specific EA (when you create more)
# Modify main.py to select different EAs
```

## Project Structure

```
trading/
├── eas/                    # Expert Advisors (trading strategies)
│   ├── __init__.py
│   ├── base_ea.py         # Base class for all EAs
│   └── simple_monitor_ea.py  # Example: price monitoring EA
├── config/                 # Configuration files
│   ├── .env.example       # Template for credentials
│   └── .env               # Your actual credentials (gitignored)
├── logs/                   # Log files (future)
├── data/                   # Historical data / cache (future)
├── utils/                  # Shared utilities (future)
├── main.py                # Main entry point
├── requirements.txt       # Python dependencies
└── README.md             # Setup instructions
```

## Architecture

### EA (Expert Advisor) Pattern

All trading strategies inherit from `BaseEA` class in `eas/base_ea.py`:

**BaseEA provides**:
- MT5 connection management (`connect()`, `disconnect()`)
- Logging infrastructure
- Standard lifecycle methods: `initialize()`, `on_tick()`, `shutdown()`
- Helper methods: `get_account_info()`, `get_tick()`, `get_symbol_info()`, `place_order()`

**Creating a new EA**:
1. Create file in `eas/` directory
2. Inherit from `BaseEA`
3. Implement required methods: `initialize()`, `on_tick()`, `shutdown()`
4. Add custom trading logic in `on_tick()` method
5. Import and run in `main.py`

**Example EA Structure**:
```python
from eas.base_ea import BaseEA
import MetaTrader5 as mt5

class MyStrategyEA(BaseEA):
    def initialize(self):
        # Setup: load indicators, set parameters, etc.
        pass

    def on_tick(self, symbol, tick):
        # Trading logic: analyze prices, make decisions
        # tick is a dict with: bid, ask, last, volume, time
        bid = tick['bid']
        ask = tick['ask']
        # Your strategy logic here
        pass

    def shutdown(self):
        # Cleanup: close positions, save state, etc.
        pass
```

### Configuration Management

- Credentials stored in `config/.env` (never committed to git)
- Uses `python-dotenv` to load environment variables
- Required variables: `MT5_LOGIN`, `MT5_PASSWORD`, `MT5_SERVER`
- Demo account recommended for testing (credentials sent by broker via email)

### Backend (Trading Engine)

- Python-based bot connects to MT5 via MetaTrader5 library
- MT5 must be **installed and running** for Python to connect
- Multiple EAs can be implemented and selected in `main.py`
- Each EA runs independently with its own logic
- Modular design allows easy addition of new strategies

### MT5 Integration

**Important**: The MetaTrader5 Python library requires MT5 terminal to be running:
- Python script → MetaTrader5 library → MT5 terminal → Broker servers
- MT5 acts as a bridge between Python and broker
- On Linux: MT5 runs via Wine or in a VM
- On Windows: Native MT5 installation

**Symbol naming**: MT5 uses different notation than other platforms:
- `EURUSD` (not `EUR_USD`)
- `GBPUSD` (not `GBP_USD`)
- `USDJPY` (not `USD_JPY`)

### Frontend (Monitoring)

- MT5 desktop application (full charting and analysis)
- MT5 mobile apps (iOS/Android)
- Manual intervention capability while bot runs
- Real-time position and P&L monitoring
- Both Python bot and manual trades share the same account

### Key Design Principles

- **Modularity**: Each EA is independent and self-contained
- **Inheritance**: All EAs extend BaseEA for consistent interface
- **Separation of Concerns**: Strategy logic separate from execution infrastructure
- **Easy Testing**: Simple Monitor EA provided for connection testing
- **Extensibility**: Easy to add new EAs without modifying existing code
- **Failsafe**: Always check MT5 connection before operations

## Common Patterns

### Getting Market Data
```python
tick = self.get_tick("EURUSD")
# Returns: {'bid': 1.08234, 'ask': 1.08245, 'last': 1.08240, 'volume': 100, 'time': 1699123456}
```

### Placing Orders
```python
# Buy order
result = self.place_order(
    symbol="EURUSD",
    order_type=mt5.ORDER_TYPE_BUY,
    volume=0.1,  # lot size
    sl=1.08000,  # stop loss
    tp=1.09000,  # take profit
    comment="My Strategy"
)
```

### Account Information
```python
account = self.get_account_info()
# Returns: {'balance': 10000.0, 'equity': 10050.0, 'margin': 100.0, 'currency': 'USD', 'leverage': 100, ...}
```

## Troubleshooting

- If `MT5 initialize() failed`: Ensure MT5 terminal is running
- If `MT5 login failed`: Check credentials in `config/.env` and server name (must be exact)
- If symbols not found: Verify symbol names match MT5 Market Watch (e.g., "EURUSD" not "EUR_USD")
- On Linux: MT5 via Wine can be finicky; VM with Windows is more stable alternative
