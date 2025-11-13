//+------------------------------------------------------------------+
//|                                                      InfoBox.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|            Display information box on chart (EURUSD - pips)      |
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
            m_labels[i] = "info_jo006_eur_" + IntegerToString(i);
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
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "=== JO006_EUR EURUSD ===");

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

        // ATR and TP/SL in pips
        string liquidityStatus = "OK";
        if (signals.atrValue < 10.0) liquidityStatus = "LOW";
        else if (signals.atrValue > 40.0) liquidityStatus = "HIGH";

        double tpPips = MathMin(signals.atrValue, config.maxTP_Pips);
        double slPips = tpPips * config.slToTpRatio;

        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("ATR: %.1f pips (%s) | TP: %.1f | SL: %.1f",
                signals.atrValue, liquidityStatus, tpPips, slPips));

        // Spread status in pips
        double currentSpread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point / 0.0001;
        string spreadStatus = (currentSpread <= 1.5) ? "OK" : "HIGH";
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("Spread: %.1f pips (%s)", currentSpread, spreadStatus));

        i++; // Empty line

        // Signals
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "SIGNALS:");
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("EMA: %s",
                (signals.maFastPrice > signals.maSlowPrice) ? "BULLISH (7>14)" : "BEARISH (7<14)"));

        string rsiStatus = "NEUTRAL";
        if (signals.rsiValue < 25) rsiStatus = "OVERSOLD";
        else if (signals.rsiValue > 75) rsiStatus = "OVERBOUGHT";
        else if (signals.rsiValue > 50) rsiStatus = "BULLISH";
        else rsiStatus = "BEARISH";

        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("RSI(7): %.1f (%s)", signals.rsiValue, rsiStatus));
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("Entry: %s", signalStatus));

        i++; // Empty line

        // Position
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "POSITION:");
        if (position.hasPosition) {
            double tpPipsPos = MathAbs(position.tpPrice - position.entryPrice) / 0.0001;
            double slPipsPos = MathAbs(position.entryPrice - position.slPrice) / 0.0001;

            ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
                StringFormat("Type: %s | Entry: %.5f",
                    (position.type == POSITION_TYPE_BUY) ? "BUY" : "SELL",
                    position.entryPrice));
            ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
                StringFormat("TP: %.5f (+%.1f pips) | SL: %.5f (-%.1f pips)",
                    position.tpPrice, tpPipsPos, position.slPrice, slPipsPos));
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
            StringFormat("Win Rate: %.1f%% | P&L: %.2f %s",
                stats.GetWinRate(), stats.GetNetProfit(), AccountInfoString(ACCOUNT_CURRENCY)));

        ChartRedraw();
    }
};
