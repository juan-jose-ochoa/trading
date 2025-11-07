#!/usr/bin/env python3
"""
Main runner script for trading EAs.
"""

import os
import sys
from dotenv import load_dotenv

# Import available EAs
from eas.simple_monitor_ea import SimpleMonitorEA


def load_config():
    """Load configuration from .env file"""
    # Try to load from config/.env first, then .env in root
    config_path = os.path.join(os.path.dirname(__file__), 'config', '.env')
    root_path = os.path.join(os.path.dirname(__file__), '.env')

    if os.path.exists(config_path):
        load_dotenv(config_path)
    elif os.path.exists(root_path):
        load_dotenv(root_path)
    else:
        print("ERROR: No .env file found!")
        print("Please copy config/.env.example to config/.env and add your credentials")
        sys.exit(1)

    # Get required environment variables
    login = os.getenv('MT5_LOGIN')
    password = os.getenv('MT5_PASSWORD')
    server = os.getenv('MT5_SERVER')

    if not login or not password or not server:
        print("ERROR: Missing MT5 credentials in .env file")
        print("Please set MT5_LOGIN, MT5_PASSWORD, and MT5_SERVER")
        sys.exit(1)

    # Convert login to int
    try:
        login = int(login)
    except ValueError:
        print("ERROR: MT5_LOGIN must be a number")
        sys.exit(1)

    return {
        'login': login,
        'password': password,
        'server': server
    }


def run_simple_monitor():
    """Run the Simple Monitor EA"""
    config = load_config()

    print("\n" + "="*50)
    print("Starting Simple Monitor EA")
    print("="*50 + "\n")
    print("IMPORTANT: Make sure MT5 is installed and running!")
    print()

    # Create and start the EA
    ea = SimpleMonitorEA(
        login=config['login'],
        password=config['password'],
        server=config['server'],
        symbols=["EURUSD", "GBPUSD", "USDJPY"]
    )

    try:
        ea.start()
        # Run for 10 ticks (about 50 seconds with 5-second intervals)
        ea.run(update_interval=5, max_ticks=10)
    except KeyboardInterrupt:
        print("\nStopping EA...")
    except Exception as e:
        print(f"\nError: {e}")
        print("\nTroubleshooting:")
        print("1. Is MT5 installed and running?")
        print("2. Are your credentials correct in config/.env?")
        print("3. Is the server name correct? (check your email from broker)")
    finally:
        ea.stop()


def main():
    """Main entry point"""
    print("Available EAs:")
    print("1. Simple Monitor EA - Test MT5 connection and monitor prices")
    print()

    # For now, just run the simple monitor
    # Later you can add a menu to choose different EAs
    run_simple_monitor()


if __name__ == "__main__":
    main()
