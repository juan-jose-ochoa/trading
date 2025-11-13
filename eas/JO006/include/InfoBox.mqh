//+------------------------------------------------------------------+
//|                                                      InfoBox.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|                        Display information box on chart          |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include "Config.mqh"

//+------------------------------------------------------------------+
//| InfoBox class - Manages on-chart information display             |
//+------------------------------------------------------------------+
class CInfoBox {
private:
    string m_labels[INFO_BOX_SIZE];

public:
    //+------------------------------------------------------------------+
    //| Initialize info box                                              |
    //+------------------------------------------------------------------+
    void Initialize() {
        for (int i = 0; i < INFO_BOX_SIZE; i++) {
            m_labels[i] = "info_jo006_" + IntegerToString(i);
            ObjectCreate(0, m_labels[i], OBJ_LABEL, 0, 0, 0);
            ObjectSetInteger(0, m_labels[i], OBJPROP_CORNER, CORNER_RIGHT_UPPER);
            ObjectSetInteger(0, m_labels[i], OBJPROP_XDISTANCE, 400);
            ObjectSetInteger(0, m_labels[i], OBJPROP_YDISTANCE, 20 + 20*i);
            ObjectSetInteger(0, m_labels[i], OBJPROP_COLOR, clrWhite);
            ObjectSetInteger(0, m_labels[i], OBJPROP_FONTSIZE, 8);
            ObjectSetString(0, m_labels[i], OBJPROP_FONT, "Consolas");
        }
    }

    //+------------------------------------------------------------------+
    //| Cleanup info box                                                 |
    //+------------------------------------------------------------------+
    void Cleanup() {
        for (int i = 0; i < INFO_BOX_SIZE; i++) {
            ObjectDelete(0, m_labels[i]);
        }
    }

    //+------------------------------------------------------------------+
    //| Update info box display                                          |
    //+------------------------------------------------------------------+
    void Update(
        const SignalData &signals,
        const PositionState &position,
        const DailyStats &stats,
        const EAConfig &config,
        string timeStatus,
        string signalStatus
    ) {
        int i = 0;

        // Header
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "=== JO006 SCALPER ===");

        // Time and session with timezone info
        MqlDateTime timeStruct;
        datetime currentTime = TimeCurrent();
        datetime gmtTime = TimeGMT();
        TimeToStruct(currentTime, timeStruct);

        int serverOffsetHours = (int)(currentTime - gmtTime) / 3600;
        string gmtOffset = StringFormat("GMT%+d", serverOffsetHours);

        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("Server: %02d:%02d:%02d %s | %s",
                timeStruct.hour, timeStruct.min, timeStruct.sec, gmtOffset, timeStatus));

        // ATR and liquidity status
        string liquidityStatus = "OK";
        if (signals.atrValue < 0.03) liquidityStatus = "LOW";
        else if (signals.atrValue > 0.08) liquidityStatus = "HIGH";

        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("ATR: %.5f (%s) | TP: %.5f | SL: %.5f",
                signals.atrValue, liquidityStatus,
                MathMin(signals.atrValue, config.maxTP_Currency),
                MathMin(signals.atrValue, config.maxTP_Currency) * config.slToTpRatio));

        // Spread status
        double currentSpread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
        string spreadStatus = (currentSpread <= 0.03) ? "OK" : "HIGH";
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("Spread: %.5f (%s)", currentSpread, spreadStatus));

        i++; // Empty line

        // Signals
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "SIGNALS:");
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("MA: %s",
                (signals.maSuperFastPrice > signals.maFastPrice) ? "BULLISH" : "BEARISH"));

        string rsiStatus = "NEUTRAL";
        if (signals.rsiValue < 30) rsiStatus = "OVERSOLD";
        else if (signals.rsiValue > 70) rsiStatus = "OVERBOUGHT";
        else if (signals.rsiValue > 50) rsiStatus = "BULLISH";
        else rsiStatus = "BEARISH";

        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("RSI: %.1f (%s)", signals.rsiValue, rsiStatus));
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("Entry: %s", signalStatus));

        i++; // Empty line

        // Position
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "POSITION:");
        if (position.hasPosition) {
            ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
                StringFormat("Type: %s | Entry: %.5f",
                    (position.type == POSITION_TYPE_BUY) ? "BUY" : "SELL",
                    position.entryPrice));
            ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
                StringFormat("TP: %.5f | SL: %.5f",
                    position.tpPrice, position.slPrice));
            ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
                StringFormat("Profit: %.2f %s",
                    position.currentProfit,
                    AccountInfoString(ACCOUNT_CURRENCY)));
        } else {
            ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "None");
            i += 2; // Skip lines
        }

        i++; // Empty line

        // Daily stats
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "STATS TODAY:");
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("Trades: %d | Win: %d | Loss: %d",
                stats.totalTrades, stats.winTrades, stats.lossTrades));
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("Win Rate: %.1f%% | P&L: %.2f",
                stats.GetWinRate(), stats.GetNetProfit()));

        ChartRedraw();
    }
};
