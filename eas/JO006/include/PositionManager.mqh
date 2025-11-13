//+------------------------------------------------------------------+
//|                                             PositionManager.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|                    Single position management with SL/TP        |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include "Config.mqh"
#include <Trade/Trade.mqh>

//+------------------------------------------------------------------+
//| Position Manager - Handles single position lifecycle            |
//+------------------------------------------------------------------+
class CPositionManager {
private:
    CTrade m_trade;
    int m_magicNumber;
    string m_symbol;

public:
    //+------------------------------------------------------------------+
    //| Constructor                                                       |
    //+------------------------------------------------------------------+
    CPositionManager() {
        m_magicNumber = 0;
        m_symbol = "";
    }

    //+------------------------------------------------------------------+
    //| Initialize                                                        |
    //+------------------------------------------------------------------+
    void Initialize(int magicNumber, string symbol) {
        m_magicNumber = magicNumber;
        m_symbol = symbol;
        m_trade.SetExpertMagicNumber(magicNumber);
    }

    //+------------------------------------------------------------------+
    //| Check if position exists                                         |
    //+------------------------------------------------------------------+
    bool HasPosition() {
        for (int i = PositionsTotal() - 1; i >= 0; i--) {
            if (PositionGetSymbol(i) != m_symbol) continue;
            if (PositionGetInteger(POSITION_MAGIC) != m_magicNumber) continue;
            return true;
        }
        return false;
    }

    //+------------------------------------------------------------------+
    //| Update position state                                            |
    //+------------------------------------------------------------------+
    bool UpdatePositionState(PositionState &state) {
        state.Reset();

        for (int i = PositionsTotal() - 1; i >= 0; i--) {
            if (PositionGetSymbol(i) != m_symbol) continue;
            if (PositionGetInteger(POSITION_MAGIC) != m_magicNumber) continue;

            state.hasPosition = true;
            state.type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
            state.entryPrice = PositionGetDouble(POSITION_PRICE_OPEN);
            state.tpPrice = PositionGetDouble(POSITION_TP);
            state.slPrice = PositionGetDouble(POSITION_SL);
            state.currentProfit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
            state.ticket = PositionGetInteger(POSITION_TICKET);
            state.openTime = (datetime)PositionGetInteger(POSITION_TIME);

            return true;
        }

        return false;
    }

    //+------------------------------------------------------------------+
    //| Open BUY position with SL/TP                                     |
    //+------------------------------------------------------------------+
    bool OpenBuy(double lotSize, double slPrice, double tpPrice) {
        double ask = SymbolInfoDouble(m_symbol, SYMBOL_ASK);

        if (m_trade.Buy(lotSize, m_symbol, ask, slPrice, tpPrice, "JO006 Scalper BUY")) {
            PrintFormat("[POSITION] BUY opened at %.5f, SL=%.5f, TP=%.5f", ask, slPrice, tpPrice);
            return true;
        } else {
            PrintFormat("[POSITION] Failed to open BUY: %s", m_trade.ResultRetcodeDescription());
            return false;
        }
    }

    //+------------------------------------------------------------------+
    //| Open SELL position with SL/TP                                    |
    //+------------------------------------------------------------------+
    bool OpenSell(double lotSize, double slPrice, double tpPrice) {
        double bid = SymbolInfoDouble(m_symbol, SYMBOL_BID);

        if (m_trade.Sell(lotSize, m_symbol, bid, slPrice, tpPrice, "JO006 Scalper SELL")) {
            PrintFormat("[POSITION] SELL opened at %.5f, SL=%.5f, TP=%.5f", bid, slPrice, tpPrice);
            return true;
        } else {
            PrintFormat("[POSITION] Failed to open SELL: %s", m_trade.ResultRetcodeDescription());
            return false;
        }
    }

    //+------------------------------------------------------------------+
    //| Close position by ticket                                         |
    //+------------------------------------------------------------------+
    bool ClosePosition(ulong ticket) {
        if (m_trade.PositionClose(ticket)) {
            PrintFormat("[POSITION] Closed position #%I64u", ticket);
            return true;
        } else {
            PrintFormat("[POSITION] Failed to close #%I64u: %s", ticket, m_trade.ResultRetcodeDescription());
            return false;
        }
    }
};
