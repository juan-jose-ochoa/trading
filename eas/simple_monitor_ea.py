"""
Simple Monitor EA - Example EA that monitors prices and displays them.
This EA demonstrates the basic structure and MT5 API connection.
"""

import time
from eas.base_ea import BaseEA


class SimpleMonitorEA(BaseEA):
    """
    Simple EA that monitors and displays current prices for specified symbols.
    Good for testing MT5 connection and familiarizing with the structure.
    """

    def __init__(self, login, password, server, symbols=None):
        """
        Initialize the Simple Monitor EA.

        Args:
            login (int): MT5 account login
            password (str): MT5 account password
            server (str): MT5 broker server
            symbols (list): List of symbols to monitor (default: EURUSD, GBPUSD)
        """
        super().__init__(login, password, server)

        # MT5 uses symbols without underscore (EURUSD not EUR_USD)
        self.symbols = symbols or ["EURUSD", "GBPUSD"]
        self.tick_count = 0

    def initialize(self):
        """Initialize the EA"""
        self.logger.info("=== Simple Monitor EA Initialized ===")
        self.logger.info(f"Server: {self.server}")
        self.logger.info(f"Monitoring symbols: {', '.join(self.symbols)}")

        # Test connection by getting account info
        try:
            account_info = self.get_account_info()
            if account_info:
                balance = account_info['balance']
                currency = account_info['currency']
                leverage = account_info['leverage']
                self.logger.info(f"Account Balance: {balance} {currency}")
                self.logger.info(f"Leverage: 1:{leverage}")
                self.logger.info("Connection to MT5 successful!")
            else:
                raise Exception("Failed to get account info")
        except Exception as e:
            self.logger.error(f"Failed to connect to MT5: {e}")
            raise

    def on_tick(self, symbol, tick):
        """
        Called on each price update.

        Args:
            symbol (str): Symbol name
            tick (dict): Tick data
        """
        bid = tick['bid']
        ask = tick['ask']
        spread = ask - bid
        time_str = time.strftime('%Y-%m-%d %H:%M:%S', time.localtime(tick['time']))

        self.logger.info(
            f"{symbol}: Bid={bid:.5f}, Ask={ask:.5f}, Spread={spread:.5f} | {time_str}"
        )

    def run(self, update_interval=5, max_ticks=None):
        """
        Run the EA continuously.

        Args:
            update_interval (int): Seconds between price updates
            max_ticks (int): Maximum number of ticks before stopping (None for infinite)
        """
        self.logger.info("Starting price monitoring...")

        while self.is_running:
            try:
                # Get current tick for each symbol
                for symbol in self.symbols:
                    tick = self.get_tick(symbol)
                    if tick:
                        self.on_tick(symbol, tick)
                    else:
                        self.logger.warning(f"No tick data for {symbol}")

                self.tick_count += 1

                # Check if we should stop
                if max_ticks and self.tick_count >= max_ticks:
                    self.logger.info(f"Reached {max_ticks} ticks. Stopping...")
                    break

                # Wait before next update
                time.sleep(update_interval)

            except KeyboardInterrupt:
                self.logger.info("Interrupted by user")
                break
            except Exception as e:
                self.logger.error(f"Error in main loop: {e}")
                time.sleep(update_interval)

    def shutdown(self):
        """Cleanup before EA stops"""
        self.logger.info(f"Total ticks processed: {self.tick_count}")
        self.logger.info("=== Simple Monitor EA Shutdown ===")
