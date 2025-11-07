//+------------------------------------------------------------------+
//|                                                TradeExecutor.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|   Handles all trade execution for MT5 (replaces MT4 OrderSend)   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include <Trade\Trade.mqh>
#include "Config.mqh"

//+------------------------------------------------------------------+
//| Trade executor class                                              |
//+------------------------------------------------------------------+
class CTradeExecutor {
private:
    CTrade            m_trade;
    EAConfig*         m_config;
    string            m_customComment;

    //+------------------------------------------------------------------+
    //| Get current price for direction                                  |
    //+------------------------------------------------------------------+
    double GetCurrentPrice(Direction dir) {
        return (dir == DIR_BUY) ?
            SymbolInfoDouble(_Symbol, SYMBOL_ASK) :
            SymbolInfoDouble(_Symbol, SYMBOL_BID);
    }

    //+------------------------------------------------------------------+
    //| Get close price for direction                                     |
    //+------------------------------------------------------------------+
    double GetClosePrice(Direction dir) {
        return (dir == DIR_BUY) ?
            SymbolInfoDouble(_Symbol, SYMBOL_BID) :
            SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    }

public:
    //+------------------------------------------------------------------+
    //| Constructor                                                       |
    //+------------------------------------------------------------------+
    CTradeExecutor(EAConfig &config, string comment) {
        m_config = &config;
        m_customComment = comment;
        m_trade.SetExpertMagicNumber(config.magicNumber);
        m_trade.SetDeviationInPoints(20);

        // Auto-detect filling mode (prefer RETURN for backtesting)
        ENUM_SYMBOL_TRADE_EXECUTION exec_mode = (ENUM_SYMBOL_TRADE_EXECUTION)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_EXEMODE);
        if(exec_mode == SYMBOL_TRADE_EXECUTION_EXCHANGE || exec_mode == SYMBOL_TRADE_EXECUTION_REQUEST) {
            m_trade.SetTypeFilling(ORDER_FILLING_RETURN);
        } else {
            m_trade.SetTypeFilling(ORDER_FILLING_FOK);
        }
    }

    //+------------------------------------------------------------------+
    //| Open market position                                              |
    //+------------------------------------------------------------------+
    bool OpenPosition(Direction dir, double lots, color clr = clrNONE) {
        ENUM_ORDER_TYPE type = (dir == DIR_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
        double price = GetCurrentPrice(dir);

        bool result = m_trade.PositionOpen(
            _Symbol,
            type,
            lots,
            price,
            0,  // SL
            0,  // TP
            m_customComment
        );

        if (!result) {
            Print("PositionOpen failed: ", m_trade.ResultRetcodeDescription());
        }

        return result;
    }

    //+------------------------------------------------------------------+
    //| Place pending order (Buy Stop / Sell Stop)                       |
    //+------------------------------------------------------------------+
    bool PlacePendingOrder(Direction dir, double price, double lots) {
        ENUM_ORDER_TYPE type = (dir == DIR_BUY) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;

        // Normalize price to symbol digits
        price = NormalizeDouble(price, _Digits);

        // Get current prices
        double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
        double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

        // Get minimum distance for stop orders
        int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
        double minDistance = stopsLevel * _Point;

        // Only validate distance if broker requires it (stopsLevel > 0)
        // Do NOT adjust price, just validate - let GridManager handle retry
        if(stopsLevel > 0) {
            if(dir == DIR_BUY) {
                // Buy Stop must be above Ask
                if(price < ask + minDistance) {
                    Print("BUY STOP price too close: ", price, " must be >= ", ask + minDistance);
                    return false;  // Reject, don't adjust
                }
            } else {
                // Sell Stop must be below Bid
                if(price > bid - minDistance) {
                    Print("SELL STOP price too close: ", price, " must be <= ", bid - minDistance);
                    return false;  // Reject, don't adjust
                }
            }
        }

        bool result = m_trade.OrderOpen(
            _Symbol,
            type,
            lots,
            0,      // limit price
            price,  // stop price
            0,      // SL
            0,      // TP
            ORDER_TIME_GTC,
            0,
            m_customComment
        );

        if (!result) {
            Print("OrderOpen (pending) failed: ", m_trade.ResultRetcodeDescription());
        } else {
            PrintFormat("Pending order placed: %s %.2f lots @ %.5f",
                        (dir == DIR_BUY) ? "BUY STOP" : "SELL STOP",
                        lots, price);
        }

        return result;
    }

    //+------------------------------------------------------------------+
    //| Close single position                                             |
    //+------------------------------------------------------------------+
    bool ClosePosition(ulong ticket) {
        bool result = m_trade.PositionClose(ticket, 100);

        if (!result) {
            Print("PositionClose failed for #", ticket, ": ", m_trade.ResultRetcodeDescription());
        }

        return result;
    }

    //+------------------------------------------------------------------+
    //| Delete pending order                                             |
    //+------------------------------------------------------------------+
    bool DeleteOrder(ulong ticket) {
        bool result = m_trade.OrderDelete(ticket);

        if (!result) {
            Print("OrderDelete failed for #", ticket, ": ", m_trade.ResultRetcodeDescription());
        }

        return result;
    }

    //+------------------------------------------------------------------+
    //| Close all positions of specific direction                         |
    //+------------------------------------------------------------------+
    int CloseAllPositions(Direction dir, bool skipLessProfitable, double targetProfit) {
        int closed = 0;
        int i;
        ENUM_POSITION_TYPE posType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

        for (i = PositionsTotal() - 1; i >= 0; i--) {
            if (PositionGetSymbol(i) == _Symbol) {
                if (PositionGetInteger(POSITION_MAGIC) != m_config.magicNumber) continue;

                if (PositionGetInteger(POSITION_TYPE) == posType) {
                    // Check if should skip this position
                    if (skipLessProfitable) {
                        double profit = PositionGetDouble(POSITION_PROFIT);
                        if (profit > 0 && profit < targetProfit) {
                            continue;
                        }
                    }

                    ulong ticket = PositionGetInteger(POSITION_TICKET);
                    if (ClosePosition(ticket)) {
                        closed++;
                    }
                }
            }
        }

        return closed;
    }

    //+------------------------------------------------------------------+
    //| Delete all pending orders of specific direction                   |
    //+------------------------------------------------------------------+
    int DeleteAllPendingOrders(Direction dir) {
        int deleted = 0;
        int i;
        ENUM_ORDER_TYPE orderType = (dir == DIR_BUY) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;

        for (i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if (ticket > 0) {
                if (OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
                if (OrderGetInteger(ORDER_MAGIC) != m_config.magicNumber) continue;

                if (OrderGetInteger(ORDER_TYPE) == orderType) {
                    if (DeleteOrder(ticket)) {
                        deleted++;
                    }
                }
            }
        }

        return deleted;
    }

    //+------------------------------------------------------------------+
    //| Get lot size based on risk level                                 |
    //+------------------------------------------------------------------+
    double GetLotSize(Risk risk) {
        int factor = 100000;

        switch(risk) {
            case LOW:
                factor = 100000;
                break;
            case MEDIUM:
                factor = 75000;
                break;
            case HIGH:
                factor = 50000;
                break;
        }

        // Adjust factor based on contract size
        // Original formula assumes 1,000 contract size (Micro account)
        // Standard accounts have 100,000 contract size
        double contractSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
        double contractSizeMultiplier = contractSize / 1000.0;  // Micro=1.0, Standard=100.0
        factor = (int)(factor * contractSizeMultiplier);

        double lots = NormalizeDouble(AccountInfoDouble(ACCOUNT_EQUITY) / factor, 2);

        // Validate lot size
        double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
        double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
        double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

        if (lots < minLot) lots = minLot;
        if (lots > maxLot) lots = maxLot;

        // Round to lot step
        lots = MathFloor(lots / lotStep) * lotStep;

        return lots;
    }

    //+------------------------------------------------------------------+
    //| Close position by ticket with specific price                      |
    //+------------------------------------------------------------------+
    bool ClosePositionAtPrice(ulong ticket, Direction dir) {
        if (!PositionSelectByTicket(ticket)) {
            Print("Position #", ticket, " not found");
            return false;
        }

        double lots = PositionGetDouble(POSITION_VOLUME);
        double closePrice = GetClosePrice(dir);

        return m_trade.PositionClose(ticket, 100);
    }
};
