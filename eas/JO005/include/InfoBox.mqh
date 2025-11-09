//+------------------------------------------------------------------+
//|                                                      InfoBox.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|                        Display information box on chart          |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include "Config.mqh"
#include "ZoneManager.mqh"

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
            m_labels[i] = "info_" + IntegerToString(i);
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
        TrendData &trend,
        GridState &buyState,
        GridState &sellState,
        GridConfig &buyConfig,
        GridConfig &sellConfig,
        CZoneManager &zoneManager,
        int buyDownward,
        int sellDownward
    ) {
        int i = 0;

        // MA info
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("MA: Fast=%.5f SuperFast=%.5f", trend.maFastPrice, trend.maSuperFastPrice));

        // Entry signals
        bool buySignal = (trend.maSuperFastPrice > trend.maFastPrice);
        bool sellSignal = (trend.maSuperFastPrice < trend.maFastPrice);
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("Entry: BUY %s  SELL %s",
                buySignal ? "YES" : "NO",
                sellSignal ? "YES" : "NO"));

        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("Balance=%.2f Equity=%.2f",
                AccountInfoDouble(ACCOUNT_BALANCE),
                AccountInfoDouble(ACCOUNT_EQUITY)));

        i++; // Empty line

        // Buy grid info
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "=== BUY GRID ===");
        if (buyState.positions > 0) {
            if (buyState.positions < INCUBATION_THRESHOLD) {
                // INCUBATION PHASE
                ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "Status: INCUBATION");
                ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
                    StringFormat("Downward: %d/1 limit", buyDownward));
            } else {
                // GROWTH PHASE
                GridZone buyZone = zoneManager.GetCurrentZone(DIR_BUY, buyState.balance, buyState.positions, buyState.targetProfit, buyConfig.maxLoss);
                ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
                    StringFormat("Zone: %s", zoneManager.ZoneToString(buyZone)));

                double thAAA, thAA, thAPlus, thB;
                zoneManager.GetZoneThresholds(buyState.positions, buyState.targetProfit, thAAA, thAA, thAPlus, thB);
                ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
                    StringFormat("TP=$%.2f AAA=$%.2f AA=$%.2f", buyState.targetProfit, thAAA, thAA));
            }
        } else {
            ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "No positions");
            i++; // Skip threshold line
        }

        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("Pos=%d Balance=%.2f",
                buyState.positions, buyState.balance));

        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("MaxRows=%d -> MaxLoss=$%.2f",
                buyConfig.maxRowsDown, buyConfig.maxLoss));

        i++; // Empty line

        // Sell grid info
        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "=== SELL GRID ===");
        if (sellState.positions > 0) {
            if (sellState.positions < INCUBATION_THRESHOLD) {
                // INCUBATION PHASE
                ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "Status: INCUBATION");
                ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
                    StringFormat("Downward: %d/1 limit", sellDownward));
            } else {
                // GROWTH PHASE
                GridZone sellZone = zoneManager.GetCurrentZone(DIR_SELL, sellState.balance, sellState.positions, sellState.targetProfit, sellConfig.maxLoss);
                ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
                    StringFormat("Zone: %s", zoneManager.ZoneToString(sellZone)));

                double thAAA, thAA, thAPlus, thB;
                zoneManager.GetZoneThresholds(sellState.positions, sellState.targetProfit, thAAA, thAA, thAPlus, thB);
                ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
                    StringFormat("TP=$%.2f AAA=$%.2f AA=$%.2f", sellState.targetProfit, thAAA, thAA));
            }
        } else {
            ObjectSetString(0, m_labels[i++], OBJPROP_TEXT, "No positions");
            i++; // Skip threshold line
        }

        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("Pos=%d Balance=%.2f",
                sellState.positions, sellState.balance));

        ObjectSetString(0, m_labels[i++], OBJPROP_TEXT,
            StringFormat("MaxRows=%d -> MaxLoss=$%.2f",
                sellConfig.maxRowsDown, sellConfig.maxLoss));

        ChartRedraw();
    }
};
