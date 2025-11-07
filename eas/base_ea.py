"""
Base EA (Expert Advisor) class for trading strategies.
All EAs should inherit from this class.
"""

import logging
from abc import ABC, abstractmethod
from datetime import datetime
import MetaTrader5 as mt5


class BaseEA(ABC):
    """Base class for all Expert Advisors"""

    def __init__(self, login, password, server):
        """
        Initialize EA with MT5 credentials.

        Args:
            login (int): MT5 account login number
            password (str): MT5 account password
            server (str): MT5 broker server name
        """
        self.login = login
        self.password = password
        self.server = server
        self.connected = False

        # Setup logging
        self.logger = logging.getLogger(self.__class__.__name__)
        self._setup_logging()

        self.is_running = False

    def _setup_logging(self):
        """Configure logging for this EA"""
        if not self.logger.handlers:
            handler = logging.StreamHandler()
            formatter = logging.Formatter(
                '%(asctime)s - %(name)s - %(levelname)s - %(message)s'
            )
            handler.setFormatter(formatter)
            self.logger.addHandler(handler)
            self.logger.setLevel(logging.INFO)

    def connect(self):
        """Connect to MT5 terminal"""
        if not mt5.initialize():
            self.logger.error(f"MT5 initialize() failed, error code: {mt5.last_error()}")
            return False

        # Login to account
        if not mt5.login(self.login, password=self.password, server=self.server):
            self.logger.error(f"MT5 login failed, error code: {mt5.last_error()}")
            mt5.shutdown()
            return False

        self.connected = True
        self.logger.info(f"Connected to MT5 account {self.login} on {self.server}")
        return True

    def disconnect(self):
        """Disconnect from MT5 terminal"""
        if self.connected:
            mt5.shutdown()
            self.connected = False
            self.logger.info("Disconnected from MT5")

    @abstractmethod
    def initialize(self):
        """Initialize EA - called once at startup"""
        pass

    @abstractmethod
    def on_tick(self, symbol, tick):
        """
        Called on each price update.

        Args:
            symbol (str): Symbol name (e.g., 'EURUSD')
            tick (dict): Current tick data with bid, ask, last, etc.
        """
        pass

    @abstractmethod
    def shutdown(self):
        """Cleanup before EA stops"""
        pass

    def start(self):
        """Start the EA"""
        self.logger.info(f"Starting {self.__class__.__name__}...")

        # Connect to MT5
        if not self.connect():
            raise ConnectionError("Failed to connect to MT5")

        self.is_running = True
        self.initialize()

    def stop(self):
        """Stop the EA"""
        self.logger.info(f"Stopping {self.__class__.__name__}...")
        self.is_running = False
        self.shutdown()
        self.disconnect()

    def get_account_info(self):
        """Get account information"""
        if not self.connected:
            self.logger.error("Not connected to MT5")
            return None

        account_info = mt5.account_info()
        if account_info is None:
            self.logger.error(f"Failed to get account info: {mt5.last_error()}")
            return None

        return account_info._asdict()

    def get_symbol_info(self, symbol):
        """
        Get symbol information.

        Args:
            symbol (str): Symbol name (e.g., 'EURUSD')

        Returns:
            dict: Symbol information
        """
        if not self.connected:
            self.logger.error("Not connected to MT5")
            return None

        symbol_info = mt5.symbol_info(symbol)
        if symbol_info is None:
            self.logger.error(f"Failed to get symbol info for {symbol}: {mt5.last_error()}")
            return None

        return symbol_info._asdict()

    def get_tick(self, symbol):
        """
        Get latest tick for a symbol.

        Args:
            symbol (str): Symbol name (e.g., 'EURUSD')

        Returns:
            dict: Tick data with bid, ask, last, volume, time
        """
        if not self.connected:
            self.logger.error("Not connected to MT5")
            return None

        tick = mt5.symbol_info_tick(symbol)
        if tick is None:
            self.logger.error(f"Failed to get tick for {symbol}: {mt5.last_error()}")
            return None

        return tick._asdict()

    def place_order(self, symbol, order_type, volume, price=None, sl=None, tp=None, comment=""):
        """
        Place a trading order.

        Args:
            symbol (str): Symbol name
            order_type (int): Order type (mt5.ORDER_TYPE_BUY, mt5.ORDER_TYPE_SELL, etc.)
            volume (float): Lot size
            price (float): Order price (None for market orders)
            sl (float): Stop loss price
            tp (float): Take profit price
            comment (str): Order comment

        Returns:
            OrderSendResult: Order result
        """
        if not self.connected:
            self.logger.error("Not connected to MT5")
            return None

        # Prepare request
        request = {
            "action": mt5.TRADE_ACTION_DEAL,
            "symbol": symbol,
            "volume": volume,
            "type": order_type,
            "deviation": 20,
            "magic": 234000,
            "comment": comment,
            "type_time": mt5.ORDER_TIME_GTC,
            "type_filling": mt5.ORDER_FILLING_IOC,
        }

        if price is not None:
            request["price"] = price
        if sl is not None:
            request["sl"] = sl
        if tp is not None:
            request["tp"] = tp

        # Send order
        result = mt5.order_send(request)
        if result is None:
            self.logger.error(f"Order send failed: {mt5.last_error()}")
            return None

        if result.retcode != mt5.TRADE_RETCODE_DONE:
            self.logger.error(f"Order failed: {result.comment}")
        else:
            self.logger.info(f"Order placed successfully: {result.order}")

        return result
