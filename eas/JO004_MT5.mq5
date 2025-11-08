//+------------------------------------------------------------------+
//|                                                   JO004_MT5.mq5 |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|                       Grid Trading EA - MT5 Refactored Version   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property link      ""
#property version   "2.00"
#property description "Grid Trading EA with Trending Mode - MT5"
#property strict

#include "include/Config.mqh"
#include "include/TradeExecutor.mqh"
#include "include/GridManager.mqh"
#include "include/TrendingManager.mqh"

//+------------------------------------------------------------------+
//| Input Parameters                                                  |
//+------------------------------------------------------------------+
input group "=== EA Settings ==="
input int                                MagicNumber = 1024256;
input int                              MaPeriodsSlow = 96; 
input int                              MaPeriodsFast = 12; 
input ENUM_TIMEFRAMES                    MaTimeFrame = PERIOD_M30;
input int                      TrandingSlopeTrending = 300; 
input int                         TrandingSlopeEnter = 180; 
input double                             RetracePips = 500; 
input bool                   CloseSkipLessProfitable = true;

input group "=== BUY GRID ==="
input bool                                BuyEnabled = true;
input Risk                                   BuyRisk = LOW;
input double                           BuyRowPrice = 0.05;     // Grid spacing (MXN: 0.03, 0.05, etc.)
input int                              BuyMaxRows = 6;         // Max grid height (1-7 rows)
input int                              BuyMaxDays = 21;        // Max grid age in days
input CloseMethod               BuyProfitCloseMethod = CM_AVERAGE;
input bool                       BuyFilterVolatility = true;
input bool                 BuyAsk50PctMoreOnTrending = true;
input bool                             BuyReduceSize = true;

input group "=== SELL GRID ==="
input bool                               SellEnabled = true;
input Risk                                  SellRisk = LOW;
input double                          SellRowPrice = 0.05;     // Grid spacing (MXN: 0.03, 0.05, etc.)
input int                             SellMaxRows = 6;         // Max grid height (1-7 rows)
input int                             SellMaxDays = 21;        // Max grid age in days
input CloseMethod              SellProfitCloseMethod = CM_AVERAGE;
input bool                      SellFilterVolatility = true;
input bool                SellAsk50PctMoreOnTrending = true;
input bool                            SellReduceSize = true;

input group "=== TRENDING ==="
input Trending                           TrDirection = TR_AUTO;
input TrendingCloseMethod              TrCloseMethod = TCM_B_PP_RATIO;
input double                             TrMinProfit = 10.00;
input double                             TrMaxProfit = 100.00;
input double                 TrMinBalanceProfitRatio = 80.0;
input double        TrMinBalancePotentialProfitRatio = -1;

//+------------------------------------------------------------------+
//| Global Variables                                                  |
//+------------------------------------------------------------------+
EAConfig                g_config;
GridConfig              g_buyConfig;
GridConfig              g_sellConfig;
TrendingConfig          g_trendingConfig;

GridState               g_buyState;
GridState               g_sellState;
TrendData               g_trendData;

CTradeExecutor*         g_executor = NULL;
CGridManager*           g_gridManager = NULL;
CTrendingManager*       g_trendingManager = NULL;

string                  g_customComment;
string                  g_infoLabels[20];  // INFO_BOX_SIZE

//+------------------------------------------------------------------+
//| Expert initialization function                                     |
//+------------------------------------------------------------------+
int OnInit() {
    // Initialize configurations
    g_config.Init(
        MagicNumber,
        MaPeriodsSlow,
        MaPeriodsFast,
        MaTimeFrame,
        TrandingSlopeTrending,
        TrandingSlopeEnter,
        RetracePips,
        CloseSkipLessProfitable
    );

    g_buyConfig.Init(
        BuyEnabled,
        BuyRisk,
        BuyRowPrice,
        BuyMaxRows,
        BuyMaxDays,
        BuyProfitCloseMethod,
        BuyFilterVolatility,
        BuyAsk50PctMoreOnTrending,
        BuyReduceSize
    );

    g_sellConfig.Init(
        SellEnabled,
        SellRisk,
        SellRowPrice,
        SellMaxRows,
        SellMaxDays,
        SellProfitCloseMethod,
        SellFilterVolatility,
        SellAsk50PctMoreOnTrending,
        SellReduceSize
    );

    g_trendingConfig.Init(
        TrDirection,
        TrCloseMethod,
        TrMinProfit,
        TrMaxProfit,
        TrMinBalanceProfitRatio,
        TrMinBalancePotentialProfitRatio
    );

    // Initialize states
    g_buyState.Reset();
    g_sellState.Reset();
    g_trendData.Reset();

    // Create managers
    g_customComment = _Symbol + " " + IntegerToString(MagicNumber);
    g_executor = new CTradeExecutor(g_config, g_customComment);
    g_gridManager = new CGridManager(g_config, g_executor);
    g_trendingManager = new CTrendingManager(g_config, g_trendingConfig);

    // Initialize UI (optional)
    InitializeInfoBox();

    Print("JO004 MT5 v2.00 initialized successfully");
    Print("Buy Grid: ", BuyEnabled ? "ENABLED" : "DISABLED");
    Print("Sell Grid: ", SellEnabled ? "ENABLED" : "DISABLED");
    Print("Trending Mode: ", EnumToString(TrDirection));

    // Grid spacing configuration
    PrintFormat("BUY Config: RowPrice=%.5f pesos, MaxRows=%d (%.3f pesos total), MaxDays=%d",
                BuyRowPrice, BuyMaxRows, BuyRowPrice * BuyMaxRows, BuyMaxDays);
    PrintFormat("  → Computed: TakeProfitPips=%.0f, MaxHeightPips=%d",
                g_buyConfig.takeProfitPips, g_buyConfig.maxHeightPips);
    PrintFormat("SELL Config: RowPrice=%.5f pesos, MaxRows=%d (%.3f pesos total), MaxDays=%d",
                SellRowPrice, SellMaxRows, SellRowPrice * SellMaxRows, SellMaxDays);
    PrintFormat("  → Computed: TakeProfitPips=%.0f, MaxHeightPips=%d",
                g_sellConfig.takeProfitPips, g_sellConfig.maxHeightPips);
    PrintFormat("RetracePips=%.0f (%.5f pesos)", RetracePips, RetracePips * _Point);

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
    if (g_gridManager != NULL) delete g_gridManager;
    if (g_trendingManager != NULL) delete g_trendingManager;

    // Remove UI elements
    CleanupInfoBox();

    Print("JO004 MT5 deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick() {
    // Update bid history for retrace detection
    g_gridManager.UpdateBidHistory();

    // Update trend signals
    g_trendingManager.UpdateSignals(g_trendData);

    // Check volatility
    g_trendingManager.IsVolatility(g_trendData);

    // Handle trade direction changes
    static Trade previousTrade = TRADE_BOTH;
    if (g_trendData.trade != previousTrade) {
        OnTradeDirectionChange(previousTrade, g_trendData.trade);
        previousTrade = g_trendData.trade;
    }

    // Process grids based on trending mode
    if (g_trendData.trending == TR_NONE) {
        ProcessNormalMode();
    } else {
        ProcessTrendingMode();
    }

    // Reduce grid size if conditions are met
    g_gridManager.ReduceGridSize(DIR_BUY, g_buyState, g_buyConfig);
    g_gridManager.ReduceGridSize(DIR_SELL, g_sellState, g_sellConfig);

    // Check and process grids
    bool canBuy = g_trendingManager.CanTrade(DIR_BUY, g_buyConfig, g_trendData);
    bool canSell = g_trendingManager.CanTrade(DIR_SELL, g_sellConfig, g_trendData);

    g_gridManager.CheckGrid(DIR_BUY, g_buyState, g_buyConfig, g_trendData, canBuy);
    g_gridManager.CheckGrid(DIR_SELL, g_sellState, g_sellConfig, g_trendData, canSell);

    // Update UI
    UpdateInfoBox();
}

//+------------------------------------------------------------------+
//| Handle trade direction changes                                    |
//+------------------------------------------------------------------+
void OnTradeDirectionChange(Trade oldTrade, Trade newTrade) {
    // Close opposite direction positions when trend changes
    if (newTrade != TRADE_BOTH && newTrade != TRADE_BUY) {
        if (g_buyState.positions + g_buyState.pendingOrders > 0) {
            g_executor.CloseAllPositions(DIR_BUY, false, 0);
            g_executor.DeleteAllPendingOrders(DIR_BUY);
            Print("Direction change: Closed all BUY positions");
        }
    }

    if (newTrade != TRADE_BOTH && newTrade != TRADE_SELL) {
        if (g_sellState.positions + g_sellState.pendingOrders > 0) {
            g_executor.CloseAllPositions(DIR_SELL, false, 0);
            g_executor.DeleteAllPendingOrders(DIR_SELL);
            Print("Direction change: Closed all SELL positions");
        }
    }
}

//+------------------------------------------------------------------+
//| Process normal grid mode                                          |
//+------------------------------------------------------------------+
void ProcessNormalMode() {
    // Calculate target profits
    g_buyState.targetProfit = g_buyConfig.takeProfitPips *
        g_executor.GetLotSize(g_buyConfig.risk) *
        g_config.pipsToPriceFactor;

    g_buyState.expectedGridProfit = g_buyState.targetProfit * g_buyState.positions *
        (g_buyConfig.ask50PctMoreOnTrending && g_trendData.trade == TRADE_BUY ? 1.5 : 1.0);

    g_sellState.targetProfit = g_sellConfig.takeProfitPips *
        g_executor.GetLotSize(g_sellConfig.risk) *
        g_config.pipsToPriceFactor;

    g_sellState.expectedGridProfit = g_sellState.targetProfit * g_sellState.positions *
        (g_sellConfig.ask50PctMoreOnTrending && g_trendData.trade == TRADE_SELL ? 1.5 : 1.0);

    // Check if should close with profit or enter trending
    if (g_buyConfig.profitCloseMethod == CM_AVERAGE &&
        (g_buyState.positions + g_buyState.pendingOrders) > g_config.closeAverageTrades) {

        if (g_buyState.balance > g_buyState.expectedGridProfit) {
            if (g_trendingManager.ShouldEnterTrending(DIR_BUY, g_buyState, g_trendData)) {
                g_trendingManager.SetTrending(TR_BUY, g_trendData);
                Print("Entered BUY trending mode");
            } else {
                g_executor.CloseAllPositions(DIR_BUY, g_config.closeSkipLessProfitable, g_buyState.targetProfit);
                g_executor.DeleteAllPendingOrders(DIR_BUY);
                Print("Closed BUY grid with profit: ", g_buyState.balance);
            }
        }
    }

    if (g_sellConfig.profitCloseMethod == CM_AVERAGE &&
        (g_sellState.positions + g_sellState.pendingOrders) > g_config.closeAverageTrades) {

        if (g_sellState.balance > g_sellState.expectedGridProfit) {
            if (g_trendingManager.ShouldEnterTrending(DIR_SELL, g_sellState, g_trendData)) {
                g_trendingManager.SetTrending(TR_SELL, g_trendData);
                Print("Entered SELL trending mode");
            } else {
                g_executor.CloseAllPositions(DIR_SELL, g_config.closeSkipLessProfitable, g_sellState.targetProfit);
                g_executor.DeleteAllPendingOrders(DIR_SELL);
                Print("Closed SELL grid with profit: ", g_sellState.balance);
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Process trending mode                                             |
//+------------------------------------------------------------------+
void ProcessTrendingMode() {
    if (g_trendData.trending == TR_BUY) {
        if (g_trendingManager.ShouldCloseTrending(DIR_BUY, g_buyState, g_trendData)) {
            g_executor.CloseAllPositions(DIR_BUY, g_config.closeSkipLessProfitable, g_buyState.targetProfit);
            g_executor.DeleteAllPendingOrders(DIR_BUY);
            g_trendingManager.SetTrending(TR_NONE, g_trendData);
            Print("Exited BUY trending mode with profit: ", g_buyState.balance);
        }
    } else if (g_trendData.trending == TR_SELL) {
        if (g_trendingManager.ShouldCloseTrending(DIR_SELL, g_sellState, g_trendData)) {
            g_executor.CloseAllPositions(DIR_SELL, g_config.closeSkipLessProfitable, g_sellState.targetProfit);
            g_executor.DeleteAllPendingOrders(DIR_SELL);
            g_trendingManager.SetTrending(TR_NONE, g_trendData);
            Print("Exited SELL trending mode with profit: ", g_sellState.balance);
        }
    }
}

//+------------------------------------------------------------------+
//| Initialize info box (optional UI)                                 |
//+------------------------------------------------------------------+
void InitializeInfoBox() {
    for (int i = 0; i < INFO_BOX_SIZE; i++) {
        g_infoLabels[i] = "info_" + IntegerToString(i);
        ObjectCreate(0, g_infoLabels[i], OBJ_LABEL, 0, 0, 0);
        ObjectSetInteger(0, g_infoLabels[i], OBJPROP_CORNER, CORNER_RIGHT_UPPER);
        ObjectSetInteger(0, g_infoLabels[i], OBJPROP_XDISTANCE, 400);
        ObjectSetInteger(0, g_infoLabels[i], OBJPROP_YDISTANCE, 20 + 20*i);
        ObjectSetInteger(0, g_infoLabels[i], OBJPROP_COLOR, clrWhite);
        ObjectSetInteger(0, g_infoLabels[i], OBJPROP_FONTSIZE, 8);
        ObjectSetString(0, g_infoLabels[i], OBJPROP_FONT, "Consolas");
    }
}

//+------------------------------------------------------------------+
//| Cleanup info box                                                  |
//+------------------------------------------------------------------+
void CleanupInfoBox() {
    for (int i = 0; i < INFO_BOX_SIZE; i++) {
        ObjectDelete(0, g_infoLabels[i]);
    }
}

//+------------------------------------------------------------------+
//| Update info box display                                           |
//+------------------------------------------------------------------+
void UpdateInfoBox() {
    int i = 0;

    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT,
        StringFormat("Slope: Slow=%.0f Fast=%.0f", g_trendData.slopeSlow, g_trendData.slopeFast));

    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT,
        StringFormat("Trade=%s Trending=%s",
            EnumToString(g_trendData.trade),
            EnumToString(g_trendData.trending)));

    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT,
        StringFormat("Volatility %s",
            g_trendData.volatility ? "🔥" : "✅"));

    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT,
        StringFormat("Balance=%.2f Equity=%.2f",
            AccountInfoDouble(ACCOUNT_BALANCE),
            AccountInfoDouble(ACCOUNT_EQUITY)));

    i++; // Empty line

    // Buy grid info
    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT, "=== BUY GRID ===");
    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT,
        StringFormat("Positions=%d Pending=%d",
            g_buyState.positions, g_buyState.pendingOrders));

    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT,
        StringFormat("Balance=%.2f (%.0f%%)",
            g_buyState.balance, g_buyState.balanceProfitRatio));

    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT,
        StringFormat("Grid: %d days, %d pips",
            g_buyState.width, g_buyState.height));

    i++; // Empty line

    // Sell grid info
    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT, "=== SELL GRID ===");
    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT,
        StringFormat("Positions=%d Pending=%d",
            g_sellState.positions, g_sellState.pendingOrders));

    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT,
        StringFormat("Balance=%.2f (%.0f%%)",
            g_sellState.balance, g_sellState.balanceProfitRatio));

    ObjectSetString(0, g_infoLabels[i++], OBJPROP_TEXT,
        StringFormat("Grid: %d days, %d pips",
            g_sellState.width, g_sellState.height));

    ChartRedraw();
}
