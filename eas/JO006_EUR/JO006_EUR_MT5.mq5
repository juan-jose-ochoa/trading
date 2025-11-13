//+------------------------------------------------------------------+
//|                                                JO006_EUR_MT5.mq5 |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|         EURUSD Scalper - EMA crossover + RSI with pip-based TP/SL|
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property link      ""
#property version   "1.00"
#property description "JO006_EUR: EURUSD scalping EA with EMA(7/14) + RSI(7), pip-based TP/SL"
#property strict

#include "include/Config.mqh"
#include "include/ScalpSignals.mqh"
#include "include/ATRCalculator.mqh"
#include "include/TimeFilter.mqh"
#include "include/PositionManager.mqh"
#include "include/InfoBox.mqh"

//+------------------------------------------------------------------+
//| Input Parameters                                                  |
//+------------------------------------------------------------------+
input group "=== EA Settings ==="
input int                                MagicNumber = 1024259;  // Unique for JO006_EUR
input ENUM_TIMEFRAMES                    Timeframe = PERIOD_M5;
input int                              MAPeriodsFast = 7;      // EMA Fast (7)
input int                              MAPeriodsSlow = 14;     // EMA Slow (14)
input int                                RSIPeriods = 7;       // RSI(7) for fast response
input int                                ATRPeriods = 14;      // ATR monitoring

input group "=== Risk Management (pips) ==="
input double                          SL_to_TP_Ratio = 1.0;    // SL:TP ratio (1.0 = 1:1)
input double                              MinTP_Pips = 8.0;     // Min TP in pips (conservative)
input double                              MaxTP_Pips = 10.0;    // Max TP in pips
input double                                 LotSize = 0.01;

input group "=== Spread Filter (pips) ==="
input double                          MaxSpread_Pips = 1.5;    // Max spread (1.5 pips - tight filter)

input group "=== Trading Hours (GMT server time) ==="
input int                                 StartHour = 7;       // Start: 07:00 GMT
input int                                   EndHour = 20;      // End: 20:00 GMT (European + NY sessions)

//+------------------------------------------------------------------+
//| Global Variables                                                  |
//+------------------------------------------------------------------+
EAConfig                g_config;
SignalData              g_signals;
PositionState           g_position;
DailyStats              g_stats;

CScalpSignals*          g_scalpSignals = NULL;
CATRCalculator*         g_atrCalculator = NULL;
CTimeFilter*            g_timeFilter = NULL;
CPositionManager*       g_positionManager = NULL;
CInfoBox*               g_infoBox = NULL;

//+------------------------------------------------------------------+
//| Expert initialization function                                     |
//+------------------------------------------------------------------+
int OnInit() {
    // Initialize configuration
    g_config.Init(
        MagicNumber,
        Timeframe,
        MAPeriodsFast,
        MAPeriodsSlow,
        RSIPeriods,
        ATRPeriods,
        SL_to_TP_Ratio,
        MinTP_Pips,
        MaxTP_Pips,
        LotSize
    );

    // Reset states
    g_signals.Reset();
    g_position.Reset();
    g_stats.Reset();

    // Create managers
    g_scalpSignals = new CScalpSignals();
    g_atrCalculator = new CATRCalculator();
    g_timeFilter = new CTimeFilter(StartHour, EndHour);
    g_positionManager = new CPositionManager();
    g_infoBox = new CInfoBox();

    // Initialize components
    if (!g_scalpSignals.Initialize(_Symbol, Timeframe, MAPeriodsFast, MAPeriodsSlow, RSIPeriods)) {
        Print("Failed to initialize ScalpSignals");
        return INIT_FAILED;
    }

    if (!g_atrCalculator.Initialize(_Symbol, Timeframe, ATRPeriods)) {
        Print("Failed to initialize ATRCalculator");
        return INIT_FAILED;
    }

    g_positionManager.Initialize(MagicNumber, _Symbol);
    g_infoBox.Initialize();

    Print("JO006_EUR Scalper MT5 v1.00 initialized successfully");

    // Display timezone info
    datetime serverTime = TimeCurrent();
    datetime gmtTime = TimeGMT();
    int serverOffsetHours = (int)(serverTime - gmtTime) / 3600;
    PrintFormat("Server Timezone: GMT%+d (Server time: %s, GMT time: %s)",
                serverOffsetHours, TimeToString(serverTime), TimeToString(gmtTime));

    PrintFormat("Symbol: %s | Timeframe: %s", _Symbol, EnumToString(Timeframe));
    PrintFormat("EMA Fast: %d, EMA Slow: %d, RSI: %d, ATR: %d",
                MAPeriodsFast, MAPeriodsSlow, RSIPeriods, ATRPeriods);
    PrintFormat("SL:TP Ratio: %.1f, TP Range: %.1f-%.1f pips",
                SL_to_TP_Ratio, MinTP_Pips, MaxTP_Pips);
    PrintFormat("Trading Hours: %02d:00-%02d:00 GMT (server time)", StartHour, EndHour);
    PrintFormat("Lot Size: %.2f", LotSize);
    PrintFormat("Spread Filter: MAX %.1f pips", MaxSpread_Pips);

    // Broker stop level info
    int stopLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
    if (stopLevel > 0) {
        double minStopDistance = stopLevel * _Point / 0.0001;
        PrintFormat("Broker Stop Level: %d points (%.1f pips minimum distance)", stopLevel, minStopDistance);
    } else {
        Print("Broker Stop Level: No minimum (any distance allowed)");
    }

    return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason) {
    // Cleanup
    if (g_scalpSignals != NULL) delete g_scalpSignals;
    if (g_atrCalculator != NULL) delete g_atrCalculator;
    if (g_timeFilter != NULL) delete g_timeFilter;
    if (g_positionManager != NULL) delete g_positionManager;

    if (g_infoBox != NULL) {
        g_infoBox.Cleanup();
        delete g_infoBox;
    }

    Print("JO006_EUR Scalper deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick() {
    // Check if new day (reset stats)
    CheckDailyReset();

    // Update signals
    if (!g_scalpSignals.UpdateSignals(g_signals)) {
        return; // Skip this tick if signals failed
    }

    // Get ATR value (in pips)
    g_signals.atrValue = g_atrCalculator.GetATR();

    // Update position state
    g_positionManager.UpdatePositionState(g_position);

    // Get time filter status
    string timeStatus = g_timeFilter.GetSessionStatus();
    bool withinHours = g_timeFilter.IsWithinTradingHours();

    // Spread filter - reject trades when spread is too wide
    double currentSpread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point / 0.0001;
    bool spreadOK = (currentSpread <= MaxSpread_Pips);

    // Combined filter
    bool canTrade = withinHours && spreadOK;

    // Get signal status
    string signalStatus = g_scalpSignals.GetSignalStatus(g_signals);

    // Try to open position if none exists
    if (!g_position.hasPosition && canTrade) {
        TryOpenPosition();
    }

    // Update display
    g_infoBox.Update(g_signals, g_position, g_stats, g_config, timeStatus, signalStatus);
}

//+------------------------------------------------------------------+
//| Verify and adjust SL/TP to respect broker's stop level          |
//+------------------------------------------------------------------+
bool AdjustStopsForBroker(double &tpDistance, double &slDistance) {
    // Get broker's minimum stop level in points
    int stopLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);

    if (stopLevel > 0) {
        double minStopDistance = stopLevel * _Point;

        // Add small buffer (10%) to avoid rejection
        minStopDistance *= 1.1;

        // Adjust if below minimum
        if (tpDistance < minStopDistance) {
            double minStopPips = minStopDistance / 0.0001;
            PrintFormat("[STOPS] TP adjusted: %.1f pips → %.1f pips (broker min)",
                        tpDistance / 0.0001, minStopPips);
            tpDistance = minStopDistance;
        }

        if (slDistance < minStopDistance) {
            double minStopPips = minStopDistance / 0.0001;
            PrintFormat("[STOPS] SL adjusted: %.1f pips → %.1f pips (broker min)",
                        slDistance / 0.0001, minStopPips);
            slDistance = minStopDistance;
        }
    }

    return true;
}

//+------------------------------------------------------------------+
//| Try to open position based on signals                            |
//+------------------------------------------------------------------+
void TryOpenPosition() {
    // Calculate SL/TP distances (in price)
    double tpDistance, slDistance;
    if (!g_atrCalculator.CalculateSLTP(g_config, tpDistance, slDistance)) {
        return; // Failed to calculate SL/TP
    }

    // Verify and adjust for broker's stop level requirements
    if (!AdjustStopsForBroker(tpDistance, slDistance)) {
        return; // Failed to adjust stops
    }

    // Check BUY signal
    if (g_scalpSignals.CanBuy(g_signals)) {
        double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
        double tpPrice, slPrice;
        g_atrCalculator.CalculatePrices(POSITION_TYPE_BUY, ask, tpDistance, slDistance, g_config.digits, tpPrice, slPrice);

        if (g_positionManager.OpenBuy(g_config.lotSize, slPrice, tpPrice)) {
            PrintFormat("[ENTRY] BUY at %.5f, TP=%.5f (+%.1f pips), SL=%.5f (-%.1f pips)",
                        ask, tpPrice, tpDistance / 0.0001, slPrice, slDistance / 0.0001);
        }
        return;
    }

    // Check SELL signal
    if (g_scalpSignals.CanSell(g_signals)) {
        double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
        double tpPrice, slPrice;
        g_atrCalculator.CalculatePrices(POSITION_TYPE_SELL, bid, tpDistance, slDistance, g_config.digits, tpPrice, slPrice);

        if (g_positionManager.OpenSell(g_config.lotSize, slPrice, tpPrice)) {
            PrintFormat("[ENTRY] SELL at %.5f, TP=%.5f (-%.1f pips), SL=%.5f (+%.1f pips)",
                        bid, tpPrice, tpDistance / 0.0001, slPrice, slDistance / 0.0001);
        }
        return;
    }
}

//+------------------------------------------------------------------+
//| Check and reset daily stats                                      |
//+------------------------------------------------------------------+
void CheckDailyReset() {
    MqlDateTime currentTime;
    datetime now = TimeCurrent();
    TimeToStruct(now, currentTime);

    MqlDateTime lastResetTime;
    TimeToStruct(g_stats.lastResetDate, lastResetTime);

    // Reset if different day
    if (currentTime.day_of_year != lastResetTime.day_of_year ||
        currentTime.year != lastResetTime.year) {
        PrintFormat("[STATS] Daily reset: Trades=%d, Win=%d (%.1f%%), P&L=%.2f",
                    g_stats.totalTrades, g_stats.winTrades,
                    g_stats.GetWinRate(), g_stats.GetNetProfit());
        g_stats.Reset();
    }
}

//+------------------------------------------------------------------+
//| Trade transaction event                                          |
//+------------------------------------------------------------------+
void OnTradeTransaction(
    const MqlTradeTransaction& trans,
    const MqlTradeRequest& request,
    const MqlTradeResult& result
) {
    // Only track deal executions for our magic number
    if (trans.type != TRADE_TRANSACTION_DEAL_ADD) return;

    // Get deal details
    ulong dealTicket = trans.deal;
    if (!HistoryDealSelect(dealTicket)) return;

    // Check if it's our deal
    if (HistoryDealGetInteger(dealTicket, DEAL_MAGIC) != MagicNumber) return;
    if (HistoryDealGetString(dealTicket, DEAL_SYMBOL) != _Symbol) return;

    // Check if it's a position close (OUT)
    ENUM_DEAL_ENTRY dealEntry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dealTicket, DEAL_ENTRY);
    if (dealEntry != DEAL_ENTRY_OUT) return;

    // Get deal profit
    double dealProfit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT) +
                        HistoryDealGetDouble(dealTicket, DEAL_SWAP) +
                        HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);

    // Update stats
    if (dealProfit > 0) {
        g_stats.AddWin(dealProfit);
        PrintFormat("[STATS] WIN: +%.2f (Total: %d trades, %.1f%% win rate, %.2f P&L)",
                    dealProfit, g_stats.totalTrades, g_stats.GetWinRate(), g_stats.GetNetProfit());
    } else {
        g_stats.AddLoss(dealProfit);
        PrintFormat("[STATS] LOSS: %.2f (Total: %d trades, %.1f%% win rate, %.2f P&L)",
                    dealProfit, g_stats.totalTrades, g_stats.GetWinRate(), g_stats.GetNetProfit());
    }
}
