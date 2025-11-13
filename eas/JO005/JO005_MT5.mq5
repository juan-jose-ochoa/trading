//+------------------------------------------------------------------+
//|                                                   JO005_MT5.mq5 |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|                  Grid Trading EA - Zone-Based Strategy (MT5)     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property link      ""
#property version   "1.00"
#property description "Grid Trading EA with Triangular Zone System - MT5"
#property strict

#include "include/Config.mqh"
#include "include/TradeExecutor.mqh"
#include "include/ZoneManager.mqh"
#include "include/GridIncubation.mqh"
#include "include/GridGrowth.mqh"
#include "include/InfoBox.mqh"

//+------------------------------------------------------------------+
//| Input Parameters                                                  |
//+------------------------------------------------------------------+
input group "=== EA Settings ==="
input int                                MagicNumber = 1024257;  // Different from JO004
input int                              MaPeriodsFast = 12;
input ENUM_TIMEFRAMES                    MaTimeFrame = PERIOD_M30;

input group "=== BUY GRID ==="
input bool                                BuyEnabled = true;
input double                           BuyRowPrice = 0.05;      // Grid spacing (MXN: 0.03, 0.05, etc.)
input double                      BuyMaxLooseTimes = 1.0;       // Max loss multiplier (incubation only)

input group "=== SELL GRID ==="
input bool                               SellEnabled = true;
input double                          SellRowPrice = 0.05;      // Grid spacing (MXN: 0.03, 0.05, etc.)
input double                     SellMaxLooseTimes = 1.0;       // Max loss multiplier (incubation only)

//+------------------------------------------------------------------+
//| Global Variables                                                  |
//+------------------------------------------------------------------+
EAConfig                g_config;
GridConfig              g_buyConfig;
GridConfig              g_sellConfig;

GridState               g_buyState;
GridState               g_sellState;
TrendData               g_trendData;

CTradeExecutor*         g_executor = NULL;
CZoneManager*           g_zoneManager = NULL;
CGridIncubation*        g_gridIncubation = NULL;
CGridGrowth*            g_gridGrowth = NULL;
CInfoBox*               g_infoBox = NULL;

string                  g_customComment;

//+------------------------------------------------------------------+
//| Expert initialization function                                     |
//+------------------------------------------------------------------+
int OnInit() {
    // Initialize configurations
    g_config.Init(
        MagicNumber,
        MaPeriodsFast,
        MaTimeFrame
    );

    g_buyConfig.Init(
        BuyEnabled,
        BuyRowPrice,
        BuyMaxLooseTimes
    );

    g_sellConfig.Init(
        SellEnabled,
        SellRowPrice,
        SellMaxLooseTimes
    );

    // Initialize states
    g_buyState.Reset();
    g_sellState.Reset();
    g_trendData.Reset();

    // Create managers
    g_customComment = _Symbol + " " + IntegerToString(MagicNumber);
    g_executor = new CTradeExecutor(g_config, g_customComment);
    g_zoneManager = new CZoneManager();
    g_gridIncubation = new CGridIncubation(*g_executor, *g_zoneManager);
    g_gridGrowth = new CGridGrowth(*g_executor, *g_zoneManager);
    g_infoBox = new CInfoBox();

    // Initialize UI
    g_infoBox.Initialize();

    Print("JO005 MT5 v1.00 initialized successfully - Zone-Based Strategy");
    Print("Buy Grid: ", BuyEnabled ? "ENABLED" : "DISABLED");
    Print("Sell Grid: ", SellEnabled ? "ENABLED" : "DISABLED");

    // Get quote currency from symbol (e.g., "MXN" from "USDMXN")
    string quoteCurrency = StringSubstr(_Symbol, 3, 3);
    if (quoteCurrency == "") quoteCurrency = "quote";

    // Grid spacing configuration
    PrintFormat("BUY Config: RowPrice=%.5f %s, MaxLooseTimes=%.1f",
                BuyRowPrice, quoteCurrency, BuyMaxLooseTimes);
    PrintFormat("  → Computed: TakeProfitPips=%.0f",
                g_buyConfig.rowPrice / _Point);
    PrintFormat("  → Incubation: Max 1 downward position, %.1fX loss limit",
                BuyMaxLooseTimes);
    PrintFormat("  → Growth: Zone-based (AAA→AA→A+→CLOSE, no degradation allowed)");

    PrintFormat("SELL Config: RowPrice=%.5f %s, MaxLooseTimes=%.1f",
                SellRowPrice, quoteCurrency, SellMaxLooseTimes);
    PrintFormat("  → Computed: TakeProfitPips=%.0f",
                g_sellConfig.rowPrice / _Point);
    PrintFormat("  → Incubation: Max 1 downward position, %.1fX loss limit",
                SellMaxLooseTimes);
    PrintFormat("  → Growth: Zone-based (AAA→AA→A+→CLOSE, no degradation allowed)");

    // Account & Symbol info
    PrintFormat("Account: Equity=$%.2f, Contract Size=%.0f, Min Lot=%.2f",
                AccountInfoDouble(ACCOUNT_EQUITY),
                SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE),
                SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN));

    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason) {
    // Cleanup
    if (g_executor != NULL) delete g_executor;
    if (g_zoneManager != NULL) delete g_zoneManager;
    if (g_gridIncubation != NULL) delete g_gridIncubation;
    if (g_gridGrowth != NULL) delete g_gridGrowth;

    if (g_infoBox != NULL) {
        g_infoBox.Cleanup();
        delete g_infoBox;
    }

    Print("JO005 MT5 deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick() {
    // Update MA signals (fast and superfast)
    UpdateMASignals(g_trendData);

    // Update grid metrics BEFORE opening positions
    UpdateGridMetricsZones(DIR_BUY, g_buyState, g_buyConfig);
    UpdateGridMetricsZones(DIR_SELL, g_sellState, g_sellConfig);
    CalculateTargetProfits();

    // Check entry signals
    bool canBuy = BuyEnabled && CanEnterTrade(DIR_BUY, g_trendData);
    bool canSell = SellEnabled && CanEnterTrade(DIR_SELL, g_trendData);

    // Open new positions if needed (this may change grid state)
    CheckGridZones(DIR_BUY, g_buyState, g_buyConfig, canBuy, g_trendData);
    CheckGridZones(DIR_SELL, g_sellState, g_sellConfig, canSell, g_trendData);

    // Re-update grid metrics AFTER opening positions (to evaluate with CURRENT state)
    UpdateGridMetricsZones(DIR_BUY, g_buyState, g_buyConfig);
    UpdateGridMetricsZones(DIR_SELL, g_sellState, g_sellConfig);
    CalculateTargetProfits();

    // INCUBATION PROTECTION (order matters: profit protection before loss limit)
    // 1. First, try to protect profit if trend reversed (close with gains)
    g_gridIncubation.CheckProfitProtection(DIR_BUY, g_buyState, g_buyConfig, g_trendData, MagicNumber);
    g_gridIncubation.CheckProfitProtection(DIR_SELL, g_sellState, g_sellConfig, g_trendData, MagicNumber);

    // 2. Then, check incubation balance limits (close if losses exceed maxLooseTimes × targetProfit)
    g_gridIncubation.CheckBalanceLimit(DIR_BUY, g_buyState, g_buyConfig, g_trendData, MagicNumber);
    g_gridIncubation.CheckBalanceLimit(DIR_SELL, g_sellState, g_sellConfig, g_trendData, MagicNumber);

    // Process zone-based strategy with CURRENT tick state (growth phase grids)
    g_gridGrowth.ProcessZones(DIR_BUY, g_buyState, g_buyConfig);
    g_gridGrowth.ProcessZones(DIR_SELL, g_sellState, g_sellConfig);

    // Update UI
    int buyDownward = g_gridIncubation.GetDownwardCount(DIR_BUY, g_buyState, MagicNumber);
    int sellDownward = g_gridIncubation.GetDownwardCount(DIR_SELL, g_sellState, MagicNumber);
    g_infoBox.Update(g_trendData, g_buyState, g_sellState, g_buyConfig, g_sellConfig, g_zoneManager, buyDownward, sellDownward);
}

//+------------------------------------------------------------------+
//| Helper functions                                                  |
//+------------------------------------------------------------------+
double PriceToPips(double price) {
    return NormalizeDouble(price, _Digits) / _Point;
}

double PipsToPrice(double pips) {
    return NormalizeDouble(pips * _Point, _Digits);
}

//+------------------------------------------------------------------+
//| Check if position exists near target price                       |
//+------------------------------------------------------------------+
bool ExistsPositionNearPrice(Direction dir, double targetPrice, double minDistancePrice) {
    ENUM_POSITION_TYPE posType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

    for (int i = PositionsTotal() - 1; i >= 0; i--) {
        if (PositionGetSymbol(i) != _Symbol) continue;
        if (PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;

        if (PositionGetInteger(POSITION_TYPE) == posType) {
            double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
            double distance = MathAbs(openPrice - targetPrice);

            // Si existe una posición a menos de minDistancePrice, retornar true
            if (distance < minDistancePrice) {
                // Posición muy cerca encontrada, bloquear entrada (sin log para no saturar)
                return true;
            }
        }
    }

    return false;
}

//+------------------------------------------------------------------+
//| Update grid metrics (simplified for zone strategy)               |
//+------------------------------------------------------------------+
void UpdateGridMetricsZones(Direction dir, GridState &state, const GridConfig &config) {
    state.Reset();

    ENUM_POSITION_TYPE posType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
    ENUM_ORDER_TYPE stopType = (dir == DIR_BUY) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;

    // Count positions and calculate metrics
    for (int i = PositionsTotal() - 1; i >= 0; i--) {
        if (PositionGetSymbol(i) != _Symbol) continue;
        if (PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;

        if (PositionGetInteger(POSITION_TYPE) == posType) {
            state.positions++;

            double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
            datetime openTime = (datetime)PositionGetInteger(POSITION_TIME);
            ulong ticket = PositionGetInteger(POSITION_TICKET);

            // Track price extremes
            if (state.absoluteExtremePrice == 0) {
                state.absoluteExtremePrice = openPrice;
                state.higherPrice = openPrice;
                state.lowerPrice = openPrice;
            } else {
                if (dir == DIR_BUY) {
                    if (openPrice < state.absoluteExtremePrice) {
                        state.absoluteExtremePrice = openPrice;
                    }
                } else {
                    if (openPrice > state.absoluteExtremePrice) {
                        state.absoluteExtremePrice = openPrice;
                    }
                }

                if (openPrice > state.higherPrice) state.higherPrice = openPrice;
                if (openPrice < state.lowerPrice || state.lowerPrice == 0) state.lowerPrice = openPrice;
            }

            // Track oldest position
            if (state.olderTime == 0 || openTime < state.olderTime) {
                state.olderTime = openTime;
                state.olderTicket = ticket;
            }

            // Calculate profit/loss
            double profit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
            if (profit < 0) {
                state.loss += profit;
            } else {
                state.profit += profit;
            }
        }
    }

    // Count pending orders
    for (int i = OrdersTotal() - 1; i >= 0; i--) {
        ulong ticket = OrderGetTicket(i);
        if (ticket == 0) continue;
        if (OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
        if (OrderGetInteger(ORDER_MAGIC) != MagicNumber) continue;

        if (OrderGetInteger(ORDER_TYPE) == stopType) {
            // Count pending orders (not stored in state anymore)
        }
    }

    // Calculate balance
    state.balance = state.profit + state.loss;
}

//+------------------------------------------------------------------+
//| Check and process grid with zone-based strategy                  |
//+------------------------------------------------------------------+
void CheckGridZones(Direction dir, GridState &state, const GridConfig &config, bool canTrade, const TrendData &trend) {
    if (!config.enabled) return;

    // Use execution price: ASK for BUY (buying price), BID for SELL (selling price)
    double currentPrice = (dir == DIR_BUY) ?
        SymbolInfoDouble(_Symbol, SYMBOL_ASK) :
        SymbolInfoDouble(_Symbol, SYMBOL_BID);

    // SIEMPRE verificar que no exista una posición cercana (protección anti-duplicados)
    if (ExistsPositionNearPrice(dir, currentPrice, config.rowPrice)) {
        return;
    }

    // FIRST POSITION: Requires MA signal (canTrade)
    if (state.positions == 0) {
        if (canTrade) {
            double lots = g_executor.GetLotSize();
            PrintFormat("[ZONE-ENTRY] Opening %s first position at %.5f, rowPrice=%.5f",
                        (dir == DIR_BUY) ? "BUY" : "SELL", currentPrice, config.rowPrice);
            g_executor.OpenPosition(dir, lots);
        }
        return;
    }

    // ADDITIONAL POSITIONS: Only require distance, NOT MA signal
    // Calculate distances from extremes
    double upwardDistance = (dir == DIR_BUY) ?
        (currentPrice - state.higherPrice) :  // Upward for BUY (profit direction)
        (state.lowerPrice - currentPrice);     // Upward for SELL (profit direction)

    double downwardDistance = (dir == DIR_BUY) ?
        (state.lowerPrice - currentPrice) :    // Downward for BUY
        (currentPrice - state.higherPrice);    // Downward for SELL

    // Open upward (unlimited - profit direction)
    if (upwardDistance >= config.rowPrice) {
        double lots = g_executor.GetLotSize();
        g_executor.OpenPosition(dir, lots);
        PrintFormat("[ZONE-UPWARD] %s position at %.5f (distance: %.5f from %.5f)",
                    (dir == DIR_BUY) ? "BUY" : "SELL", currentPrice, upwardDistance,
                    (dir == DIR_BUY) ? state.higherPrice : state.lowerPrice);
    }
    // Open downward (limited by incubation only, no maxLoss)
    else if (downwardDistance >= config.rowPrice) {
        // INCUBATION PHASE (positions < INCUBATION_THRESHOLD): Max 1 downward position
        if (state.positions < INCUBATION_THRESHOLD) {
            // Check incubation limit before opening (predict if new position will exceed limit)
            if (g_gridIncubation.HandleLimit(dir, state, trend, MagicNumber, currentPrice)) {
                // Limit reached, handled by incubation logic
                return;
            }
        }

        // Open downward position (no maxLoss check - protection comes from zone degradation rule)
        double lots = g_executor.GetLotSize();
        g_executor.OpenPosition(dir, lots);

        if (state.positions < INCUBATION_THRESHOLD) {
            PrintFormat("[INCUBATION-DOWNWARD] %s position at %.5f (distance: %.5f, downward count will be %d/1)",
                        (dir == DIR_BUY) ? "BUY" : "SELL", currentPrice, downwardDistance,
                        g_gridIncubation.GetDownwardCount(dir, state, MagicNumber) + 1);
        } else {
            PrintFormat("[GROWTH-DOWNWARD] %s position at %.5f (distance: %.5f from %.5f, balance: %.2f)",
                        (dir == DIR_BUY) ? "BUY" : "SELL", currentPrice, downwardDistance,
                        (dir == DIR_BUY) ? state.lowerPrice : state.higherPrice,
                        state.balance);
        }
    }
}

//+------------------------------------------------------------------+
//| Update MA signals and RSI (for monitoring and analysis)          |
//+------------------------------------------------------------------+
void UpdateMASignals(TrendData &trend) {
    // MA handles for entry signals
    static int maFastHandle = INVALID_HANDLE;
    static int maSuperFastHandle = INVALID_HANDLE;
    static int rsiHandle = INVALID_HANDLE;

    // Initialize handles on first run
    if (maFastHandle == INVALID_HANDLE) {
        maFastHandle = iMA(_Symbol, MaTimeFrame, MaPeriodsFast, 0, MODE_SMMA, PRICE_CLOSE);
        maSuperFastHandle = iMA(_Symbol, MaTimeFrame, 2, 0, MODE_SMMA, PRICE_CLOSE);
        rsiHandle = iRSI(_Symbol, MaTimeFrame, 14, PRICE_CLOSE);  // Standard RSI(14)
    }

    double maFastValues[];
    double maSuperFastValues[];
    double rsiValues[];

    ArrayResize(maFastValues, 1);
    ArrayResize(maSuperFastValues, 1);
    ArrayResize(rsiValues, 1);

    ArraySetAsSeries(maFastValues, true);
    ArraySetAsSeries(maSuperFastValues, true);
    ArraySetAsSeries(rsiValues, true);

    // Get current values
    if (CopyBuffer(maFastHandle, 0, 0, 1, maFastValues) == 1) {
        trend.maFastPrice = maFastValues[0];
    }

    if (CopyBuffer(maSuperFastHandle, 0, 0, 1, maSuperFastValues) == 1) {
        trend.maSuperFastPrice = maSuperFastValues[0];
    }

    if (CopyBuffer(rsiHandle, 0, 0, 1, rsiValues) == 1) {
        trend.rsiValue = rsiValues[0];
    }
}

//+------------------------------------------------------------------+
//| Calculate target profits and max loss for both grids             |
//+------------------------------------------------------------------+
void CalculateTargetProfits() {
    double lotSize = g_executor.GetLotSize();

    double buyTakeProfitPips = g_buyConfig.rowPrice / _Point;
    double sellTakeProfitPips = g_sellConfig.rowPrice / _Point;

    g_buyState.targetProfit = buyTakeProfitPips * lotSize * g_config.pipsToPriceFactor;
    g_sellState.targetProfit = sellTakeProfitPips * lotSize * g_config.pipsToPriceFactor;
}

//+------------------------------------------------------------------+
//| Check if can enter trade (superfast above/below fast)             |
//+------------------------------------------------------------------+
bool CanEnterTrade(Direction dir, const TrendData &trend) {
    if (dir == DIR_BUY) {
        // BUY: Enter when superfast is above fast (upward momentum)
        return (trend.maSuperFastPrice > trend.maFastPrice);
    } else {
        // SELL: Enter when superfast is below fast (downward momentum)
        return (trend.maSuperFastPrice < trend.maFastPrice);
    }
}

