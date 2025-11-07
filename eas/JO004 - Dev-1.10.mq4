//+------------------------------------------------------------------+
//|                                                        JO003.mq4 |
//|                                  Copyright 2016, Juan Jose Ochoa |
//|                                                                  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2016, Juan Jose Ochoa"
#property link      ""
#property version   "1.10"
#property strict

enum Risk {LOW, MEDIUM, HIGH};
enum Signal {UP, DOWN, SIDE};
enum Trade {TRADE_BUY, TRADE_SELL, TRADE_BOTH, TRADE_NONE};
enum Trending {TR_AUTO, TR_BUY, TR_SELL, TR_NONE};
enum CloseMethod {CM_EACH, CM_AVERAGE};
enum TrendingCloseMethod {TCM_CROSS_FAST, TCM_CROSS_SLOW,
                          TCM_TREND_FAST, TCM_TREND_SLOW,
                          TCM_PROFIT_RANGE, TCM_B_P_RATIO, TCM_B_PP_RATIO};

input int                                MagicNumber = 1024256;
input int                              MaPeriodsSlow = 160;
input int                              MaPeriodsFast = 26;
input int                                MaTimeFrame = PERIOD_M30;
input int                      TrandingSlopeTrending = 15;
input int                         TrandingSlopeEnter = 9;
input double                             RetracePips = 20;
input bool                   CloseSkipLessProfitable = true;

input string                            BuyVariables = "- - - - BUY GRID - - - -";
input bool                                BuyEnabled = false;
input Risk                                   BuyRisk = LOW;
input double                       BuyTakeProfitPips = 400;
input int                           BuyMaxHeightPips = 2400;   
input int                            BuyMaxWidthDays = 21;
input CloseMethod               BuyProfitCloseMethod = CM_AVERAGE;
input bool                       BuyFilterVolatility = true;
input bool                 BuyAsk50PctMoreOnTrending = true;
input bool                             BuyReduceSize = true;

input string                           SellVariables = "- - - - SELL GRID - - - -";
input bool                               SellEnabled = false;
input Risk                                  SellRisk = LOW;
input double                      SellTakeProfitPips = 400;
input int                          SellMaxHeightPips = 2400;   
input int                           SellMaxWidthDays = 21;
input CloseMethod              SellProfitCloseMethod = CM_AVERAGE;
input bool                      SellFilterVolatility = true;
input bool                SellAsk50PctMoreOnTrending = true;
input bool                            SellReduceSize = true;

input string                             TrVariables = "- - - - TRENDING - - - -";
input Trending                           TrDirection = TR_AUTO;
input TrendingCloseMethod              TrCloseMethod = TCM_B_PP_RATIO;
input double                             TrMinProfit = 10.00;
input double                             TrMaxProfit = 100.00;
input double                 TrMinBalanceProfitRatio = 80.0;
input double        TrMinBalancePotentialProfitRatio = -1;
input int                            TrBlockSizePips = 200;

string info[40]={"info01","info02","info03","info04","info05","info06","info07","info08","info09","info10",
                 "info11","info12","info13","info14","info15","info16","info17","info18","info19","info20",
                 "info21","info22","info23","info24","info25","info26","info27","info28","info29","info30",
                 "info31","info32","info33","info34","info35","info36","info37","info38","info39","info40"};

long   ChartId=0;
int    SubWindow=0;
double Bids[200];
string CustomComment;
int    Buys, BuyStops, Sells, SellStops;
int    BuyWidth, BuyHeight, SellWidth, SellHeight;
int    OlderSellTicket, OlderBuyTicket;
double SellBalance, SellProfit, SellLose, SellBalanceProfitRatio;
double BuyBalance, BuyProfit, BuyLose, BuyBalanceProfitRatio;
double BuyPotentialProfit, BuyBalancePotentialProfitRatio;
double SellPotentialProfit, SellBalancePotentialProfitRatio;
double SellTargetProfit, SellExpectedGridProfit, BuyTargetProfit, BuyExpectedGridProfit;
double SlopeSlow, SlopeFast, SlopeSuperFast;
double MaSlowPrice, MaFastPrice, MaSuperFastPrice;
Signal signal = SIDE;
Trade  trade = TRADE_BOTH;
int    CloseAverageTrades = 1;
bool   Volatility = false;
Trending trending = TR_NONE;
string CURRENT_TRENDING;
double TickValue, LotSize, PIPS_TO_PRICE_FACTOR; 
double minBPP;
 
int OnInit() {
   CURRENT_TRENDING = "JO_CURRENT_TRENDING_"+Symbol()+"_"+IntegerToString(MagicNumber);
   CustomComment  = Symbol()+" "+IntegerToString(MagicNumber);
   int InfoSize = ArraySize(info);
   for (int i=0; i<InfoSize; i++) { 
       ObjectCreate(ChartId,info[i],OBJ_LABEL,SubWindow,0,0);
       ObjectSetInteger(ChartId,info[i], OBJPROP_CORNER, CORNER_RIGHT_UPPER);
       ObjectSetInteger(ChartId,info[i], OBJPROP_XDISTANCE, 300);
       ObjectSetInteger(ChartId,info[i], OBJPROP_YDISTANCE, 20+9*i);
       setTextInfo(info[i],"");
   }
   //Actualiza la variable global del current trending;
   setCurrentTrending(TrDirection);
   TickValue = MarketInfo(Symbol(), MODE_TICKVALUE);
   LotSize   = MarketInfo(Symbol(), MODE_LOTSIZE);
   PIPS_TO_PRICE_FACTOR = LotSize * TickValue / 100000;
   return(INIT_SUCCEEDED);
}
 
void OnDeinit(const int reason) {
  GlobalVariableDel(CURRENT_TRENDING);
}

void OnTick() {
 
  // Retracement
  // Store last 100 bids
  int count = ArraySize(Bids);
  if (count < 100) {
    //No hay suficiente informacion sobre el precio
    return;
  }
  if (ArrayCopy(Bids, Bids, 1, 0, count - 1) == count -1) {
    Bids[0] = Bid;
  }
  
  //Signal
  Signal newSignal = getSignal();
  if (signal != newSignal) {
    signal = newSignal;
  }

  //Trade Direction
  Trade newTrade;
  if (SlopeSlow > TrandingSlopeTrending) {
    newTrade = TRADE_BUY;
  } else if (SlopeSlow < -TrandingSlopeTrending) {
    newTrade = TRADE_SELL;
  } else {
    newTrade = TRADE_BOTH;
  }
  
  // Cambio de direccion 
  if (trade != newTrade) { 
    trade = newTrade;
    if (trade != TRADE_BOTH && trade != TRADE_BUY) {    
      if (Buys + BuyStops > 0) {
        closeAll(OP_BUY, false);
        closeAll(OP_BUYSTOP, false);
        addTag("Direction",clrViolet);  
      }
    }
    if (trade != TRADE_BOTH && trade != TRADE_SELL) {    
      if (Sells + SellStops > 0){
        closeAll(OP_SELL, false);
        closeAll(OP_SELLSTOP, false);
        addTag("Direction",clrViolet);  
      }
    }
  }
  trending = getCurrentTrending();
  if (trending == TR_NONE) {
    BuyTargetProfit = BuyTakeProfitPips * getLotSize(BuyRisk) * PIPS_TO_PRICE_FACTOR;
    BuyExpectedGridProfit = BuyTargetProfit * Buys * (BuyAsk50PctMoreOnTrending && trade == TRADE_BUY?1.5:1);
    if (BuyProfitCloseMethod == CM_AVERAGE && (Buys + BuyStops) > CloseAverageTrades) {
      if (BuyBalance > BuyExpectedGridProfit) {
        if (TrDirection == TR_AUTO && trade == TRADE_BUY && !closeBuyTrending()) {
          // Intenta ponerse en trending automaticamente
          setCurrentTrending(TR_BUY);
        } else {
          closeAll(OP_BUY, CloseSkipLessProfitable);
          closeAll(OP_BUYSTOP, CloseSkipLessProfitable);
          addTag("Profit",clrViolet);  
        }
      }
    }

    SellTargetProfit = SellTakeProfitPips * getLotSize(SellRisk) * PIPS_TO_PRICE_FACTOR;
    SellExpectedGridProfit = SellTargetProfit * Sells * (SellAsk50PctMoreOnTrending && trade == TRADE_SELL?1.5:1);
    if (SellProfitCloseMethod == CM_AVERAGE && (Sells + SellStops) > CloseAverageTrades) {
      if (SellBalance > SellExpectedGridProfit) {
        if (TrDirection == TR_AUTO && trade == TRADE_SELL && !closeSellTrending()){
          // Intenta ponerse en trending automaticamente 
          setCurrentTrending(TR_SELL);
        } else {
          closeAll(OP_SELL, CloseSkipLessProfitable);
          closeAll(OP_SELLSTOP, CloseSkipLessProfitable);
          addTag("Profit",clrViolet);  
        }  
      }
    }
  } else {
    //Tranding
    switch (trending) {
    case TR_BUY: {
      if (closeBuyTrending()) {
        closeAll(OP_BUY, CloseSkipLessProfitable);
        closeAll(OP_BUYSTOP, CloseSkipLessProfitable);
        addTag("Profit Trending",clrViolet);
        setCurrentTrending(TR_NONE);      
      }
      break;
    }  
    case TR_SELL: {
      if (closeSellTrending()) {
        closeAll(OP_SELL, CloseSkipLessProfitable);
        closeAll(OP_SELLSTOP, CloseSkipLessProfitable);
        addTag("Profit Trending",clrViolet); 
        setCurrentTrending(TR_NONE);      
      }    
      break; 
    }
    }
  }
  reduceBuySize();
  reduceSellSize();
  checkBuy();
  checkSell();
  updateInfoBox();
}

void reduceBuySize() {
  if (!BuyReduceSize) {
    return;
  }
  double profits[], totalWinning=0, maxLosing= NULL;
  int orders[], maxLosingId = NULL; 
  if (Buys + BuyStops < 3) {
    return;
  }
  if (BuyBalance >= BuyTargetProfit) {
    // CLOSE TAG
    addTag("Reduce Size",clrViolet);
    closeAll(OP_BUYSTOP,false);
    closeAll(OP_BUY,false);
  }
  int TotalOrders = OrdersTotal();
  for(int i = TotalOrders - 1; i >= 0; i--) {
    if(OrderSelect(i,SELECT_BY_POS)==false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      continue;
    }
    if (OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber) {
      continue;
    }
    
    if (OrderType() == OP_BUY) { 
      double profit = OrderProfit() + OrderSwap() + OrderCommission();
      if (profit > 0) {
        //Winnings
        totalWinning += profit;
        int size = ArraySize(profits);
        ArrayResize( profits, size+1 );
        ArrayResize( orders, size+1 );
        profits[size] = profit;
        orders[size] = OrderTicket();
      } else {
        //Losing
        if (maxLosing == NULL || maxLosing > profit) {
          maxLosing = profit;
          maxLosingId = OrderTicket();
        }
      }
    }
    
  }
  //Si no tiene perdidas, no cierra
  if (maxLosing == NULL) {
    return;
  }
  
  // No hay suficiente utilidad
  if (MathAbs(maxLosing)+BuyTargetProfit >= totalWinning) {
    return;
  }
  
  // CLOSE TAG
  addTag("Reduce Size",clrViolet);
  //Close Max Losing
  for (int idx = 0; idx < ArraySize(orders); idx++) {
    if (OrderSelect(orders[idx], SELECT_BY_TICKET, MODE_TRADES) == false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      continue;
    }
    if (!OrderClose(OrderTicket(), OrderLots(), NormalizeDouble(Bid,Digits), 100, clrGold)) {
      Print("OrderClose FAILED to close with error #",GetLastError());
    }
  }
  //Close Max Losing
  if (OrderSelect(maxLosingId, SELECT_BY_TICKET, MODE_TRADES) == false) {
    Print("Access open orders failed with error (",GetLastError(),")");
  } else if (!OrderClose(OrderTicket(), OrderLots(), NormalizeDouble(Bid,Digits), 100, clrGold)) {
    Print("OrderClose FAILED to close with error #",GetLastError());
  }
  if (Buys == 0) {
    closeAll(OP_BUYSTOP,false);
  }
    
}

void reduceSellSize() {
  if (!SellReduceSize) {
    return;
  }
  double profits[], totalWinning=0, maxLosing= NULL;
  int orders[], maxLosingId = NULL; 
  if (Sells + SellStops < 3) {
    return;
  }
  if (SellBalance >= SellTargetProfit) {
    // CLOSE TAG
    addTag("Reduce Size",clrViolet);
    closeAll(OP_SELLSTOP,false);
    closeAll(OP_SELL,false);
  }

  int TotalOrders = OrdersTotal();
  for(int i = TotalOrders - 1; i >= 0; i--) {
    if(OrderSelect(i,SELECT_BY_POS)==false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      continue;
    }
    if (OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber) {
      continue;
    }
    
    if (OrderType() == OP_SELL) { 
      double profit = OrderProfit() + OrderSwap() + OrderCommission();
      if (profit > 0) {
        //Winnings
        totalWinning += profit;
        int size = ArraySize(profits);
        ArrayResize( profits, size+1 );
        ArrayResize( orders, size+1 );
        profits[size] = profit;
        orders[size] = OrderTicket();
      } else {
        //Losing
        if (maxLosing == NULL || maxLosing > profit) {
          maxLosing = profit;
          maxLosingId = OrderTicket();
        }
      }
    }
    
  }
  //Si no tiene perdidas, no cierra
  if (maxLosing == NULL) {
    return;
  }
  
  // No hay suficiente utilidad
  if (MathAbs(maxLosing)+ SellTargetProfit> totalWinning) {
    return;
  }
  
  // CLOSE TAG
  addTag("Reduce Size",clrViolet);
  //Close Max Losing
  for (int idx = 0; idx < ArraySize(orders); idx++) {
    if (OrderSelect(orders[idx], SELECT_BY_TICKET, MODE_TRADES) == false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      continue;
    }
    if (!OrderClose(OrderTicket(), OrderLots(), NormalizeDouble(Bid,Digits), 100, clrGold)) {
      Print("OrderClose FAILED to close with error #",GetLastError());
    }
  }
  //Close Max Losing
  if (OrderSelect(maxLosingId, SELECT_BY_TICKET, MODE_TRADES) == false) {
    Print("Access open orders failed with error (",GetLastError(),")");
  } else if (!OrderClose(OrderTicket(), OrderLots(), NormalizeDouble(Bid,Digits), 100, clrGold)) {
    Print("OrderClose FAILED to close with error #",GetLastError());
  }
  
  if (Sells == 0) {
    closeAll(OP_SELLSTOP,false);
  }
}

void checkBuy() {
  //OPEN an order if neccesary
  double HigherPrice = NULL;
  double LowerPrice = NULL;
  double AbsoluteLowerPrice = NULL;
  datetime Older = NULL;
  double buyStops[];
  Buys = 0;
  BuyStops = 0;
  BuyProfit = 0;
  BuyLose = 0;
  int TotalOrders = OrdersTotal();
  for(int i = TotalOrders - 1; i >= 0; i--) {
    if(OrderSelect(i,SELECT_BY_POS)==false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      continue;
    }
    if (OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber ||
       (OrderType() != OP_BUY && OrderType() != OP_BUYSTOP)) {
      continue;
    }
    
    if (AbsoluteLowerPrice == NULL || OrderOpenPrice() < AbsoluteLowerPrice) {
      AbsoluteLowerPrice = OrderOpenPrice();
    }
    if (OrderType() == OP_BUY) { 
      Buys++;
      double profit = OrderProfit()+ OrderSwap() + OrderCommission();  
      if (profit < 0) {
        BuyLose += profit;
      } else {
        BuyProfit += profit;
      }
      BuyBalance = BuyProfit + BuyLose;
      if (BuyBalance > 0) {
        BuyBalanceProfitRatio = 100 * BuyBalance / BuyProfit;
      } else {
        BuyBalanceProfitRatio = NULL;
      }
      //Higher, Lower
      if (HigherPrice == NULL || OrderOpenPrice() > HigherPrice) {
        HigherPrice = OrderOpenPrice();
      }
      if (LowerPrice == NULL || OrderOpenPrice() < LowerPrice) {
        LowerPrice = OrderOpenPrice();
      }
      
      //Older
      if (Older == NULL || OrderOpenTime() < Older) {
        Older = OrderOpenTime();
        OlderBuyTicket = OrderTicket();
      }
    } else if (OrderType() == OP_BUYSTOP) {
        BuyStops++;
        //Guarda los precios de los BuyStop
        int size = ArraySize(buyStops);
        ArrayResize( buyStops, size+1 );
        buyStops[size] = NormalizeDouble(OrderOpenPrice(), Digits);      
    }
  }
  
  //Potential Profit
  BuyPotentialProfit = getBuyPotentialProfit(AbsoluteLowerPrice);
  if (BuyBalance <= 0) {
    BuyBalancePotentialProfitRatio = 0;
  } else if (BuyBalancePotentialProfitRatio <=0 || BuyBalance > BuyPotentialProfit) {
    BuyBalancePotentialProfitRatio = 100;
  } else {
    BuyBalancePotentialProfitRatio = 100 * BuyBalance / BuyPotentialProfit;
  }
  
  //Height, Width
  BuyHeight = (int) priceToPips(HigherPrice - LowerPrice);
  if (Older != NULL) {
    BuyWidth = (int) (TimeCurrent() - Older) / (60*60*24);
  } else {
    BuyWidth = 0;
  }  

  //Buy
  if (Buys == 0 /*&& BuyStops == 0*/) {
      // La primera Compra, la condiciona a que la tendencia lenta sea a la compra
      if (SlopeSlow > 0) {
        doBuy();
      }
  } else {
    double pipsUp = priceToPips(Bid-HigherPrice);
    if (trending == TR_BUY && pipsUp > TrBlockSizePips) {
      // Tranding
      doBuy();
    } else if (trending == TR_NONE && pipsUp > BuyTakeProfitPips) {
      // Regular open order
      doBuy();
    }
  }
  //Buy Stop
  double pipsDown = priceToPips(LowerPrice - Bid);
  if (LowerPrice != NULL && pipsDown >0) {
    // Losing
    int times = (int) (pipsDown / BuyTakeProfitPips);
    double mod = MathMod(pipsDown, BuyTakeProfitPips);
    if (times >= 1 && mod > 20) {
      double price = NormalizeDouble(LowerPrice - pipsToPrice(BuyTakeProfitPips * (times)),Digits);
      int size = ArraySize(buyStops);
      bool exists = false;
      for (int i=0; i<size; i++) {
        if (MathAbs(priceToPips(buyStops[i]-price))<20) {
          exists = true;
          break;
        }
      }
      if (!exists) {
        doBuyStop(price);
      }
    }
  }

  // OVERFLOW Close Older
  if (BuyBalance < 0 && (BuyWidth > BuyMaxWidthDays || BuyHeight > BuyMaxHeightPips)) {
    if(OrderSelect(OlderBuyTicket,SELECT_BY_TICKET)==false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      addTag("Older",clrViolet);  
    } else {
      if (!OrderClose(OrderTicket(), OrderLots(), Bid, 3, clrGold)) {
        Print("OrderClose failed to close with error #",GetLastError());
      }    
    }
  }
      
  if ((Buys + BuyStops) <= CloseAverageTrades || BuyProfitCloseMethod == CM_EACH) {
    // Check each order to CLOSE
    bool retrace = retraceBuy();
    int TotalOrders2 = OrdersTotal();
    for(int i = TotalOrders2 - 1; i >= 0 ; i--) {
      if(OrderSelect(i,SELECT_BY_POS)==false) {
        Print("Access open orders failed with error (",GetLastError(),")");
        continue;
      }
      if (OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || OrderType() != OP_BUY) {
        continue;
      }
      double pips = priceToPips(Bid-OrderOpenPrice());
      if (pips >= BuyTakeProfitPips) {
        // Close on retrace
        if (retrace) {
          if (!OrderClose(OrderTicket(), OrderLots(), Bid, 3, clrGold)) {
            Print("OrderClose failed to close with error #",GetLastError());
          }
        }
      }
    }
  }  
  
}

void checkSell() {
  //OPEN an order if neccesary
  double HigherPrice = NULL;
  double AbsoluteHigherPrice = NULL;
  double LowerPrice = NULL;
  datetime Older = NULL;
  double sellStops[];
  Sells = 0;
  SellStops = 0;
  SellProfit = 0;
  SellLose = 0;
  int TotalOrders = OrdersTotal();
  for(int i = TotalOrders - 1; i >= 0 ; i --) {  
    if(OrderSelect(i,SELECT_BY_POS)==false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      continue;
    }
    if (OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || 
       (OrderType() != OP_SELL && OrderType() != OP_SELLSTOP)) {
      continue;
    }
    
    if (AbsoluteHigherPrice == NULL || OrderOpenPrice() > AbsoluteHigherPrice) {
      AbsoluteHigherPrice = OrderOpenPrice();
    }
      
    if (OrderType() == OP_SELL) { 
      Sells++;
      double profit = OrderProfit()+ OrderSwap() + OrderCommission();  
      if (profit < 0) {
        SellLose += profit;
      } else {
        SellProfit += profit;
      }
      SellBalance = SellProfit + SellLose;
      if (SellBalance > 0) {
        SellBalanceProfitRatio = 100 * SellBalance / SellProfit;
      } else {
        SellBalanceProfitRatio = NULL;
      }
      // Higher, Lower
      if (HigherPrice == NULL || OrderOpenPrice() > HigherPrice) {
        HigherPrice = OrderOpenPrice();
      }
      if (LowerPrice == NULL || OrderOpenPrice() < LowerPrice) {
        LowerPrice = OrderOpenPrice();
      }
      //Older
      if (Older == NULL || OrderOpenTime() < Older) {
        Older = OrderOpenTime();
        OlderSellTicket = OrderTicket();
      }
    } else if (OrderType() == OP_SELLSTOP) {
        SellStops++;
        //Guarda los precios de los BuyStop
        int size = ArraySize(sellStops);
        ArrayResize( sellStops, size+1 );
        sellStops[size] = NormalizeDouble(OrderOpenPrice(), Digits);      
    }
  }
  //Potential Profit
  SellPotentialProfit = getSellPotentialProfit(AbsoluteHigherPrice);
  if (SellBalance <= 0) {
    SellBalancePotentialProfitRatio = 0;
  } else if (SellBalancePotentialProfitRatio <=0 || SellBalance > SellPotentialProfit) {
    SellBalancePotentialProfitRatio = 100;
  } else {
    SellBalancePotentialProfitRatio = 100 * SellBalance / SellPotentialProfit;
  }     
  //Height, Width
  SellHeight = (int) priceToPips(HigherPrice - LowerPrice);
  if (Older != NULL) {
    SellWidth = (int) (TimeCurrent() - Older) / (60*60*24);
  } else {
    SellWidth = 0;
  }
  
  // Sell
  if (Sells == 0 /*&& SellStops == 0*/) {
      // La primera venta, la condiciona a que la tendencia rapida sea a la venta
      if (SlopeSlow < 0) {
        doSell();
      }  
  } else {
    // Hace una nueva venta antes del takeProfit
    double pipsDown = priceToPips(LowerPrice - Ask);
    if (trending == TR_SELL && pipsDown > TrBlockSizePips) {
      // Tranding
      doSell();
    } else if (trending == TR_NONE && pipsDown > BuyTakeProfitPips) {
      // Regular open order
      doSell();
    }    
  }
  //Sell Stops
  double pipsUp = priceToPips(Ask - HigherPrice);
  if (HigherPrice != NULL && pipsUp >0) {
    // Losing
    int times = (int) (pipsUp / SellTakeProfitPips);
    double mod = MathMod(pipsUp, SellTakeProfitPips);
    if (times >= 1 && mod > 20) {
      double price = NormalizeDouble(HigherPrice + pipsToPrice(SellTakeProfitPips * (times)),Digits);
      int size = ArraySize(sellStops);
      bool exists = false;
      for (int i=0; i<size; i++) {
        if (MathAbs(priceToPips(sellStops[i]-price))<20) {
          exists = true;
          break;
        }
      }
      if (!exists) {
        doSellStop(price);
      }
    }
  }
  //OVERFLOW Close Older
  if ( SellBalance < 0 && (SellWidth > SellMaxWidthDays  || SellHeight > SellMaxHeightPips)) {
    if(OrderSelect(OlderSellTicket,SELECT_BY_TICKET)==false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      addTag("Older",clrViolet);  
    } else {
      if (!OrderClose(OrderTicket(), OrderLots(), Ask, 3, clrGold)) {
        Print("OrderClose failed to close with error #",GetLastError());
      }  
    }
  }
  
  if ((Sells + SellStops) <= CloseAverageTrades || SellProfitCloseMethod == CM_EACH) {  
    // Check each order to CLOSE
    bool retrace = retraceSell();
    int TotalOrders2 = OrdersTotal();
    for(int i = TotalOrders2 - 1; i >= 0 ; i--) {
      if(OrderSelect(i,SELECT_BY_POS)==false) {
        Print("Access open orders failed with error (",GetLastError(),")");
        continue;
      }
      if (OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || OrderType() != OP_SELL) {
        continue;
      }
      double pips = priceToPips(OrderOpenPrice()- Ask);
      if (pips >= SellTakeProfitPips) {
        // Close on retrace
        if (retrace) {
          if (!OrderClose(OrderTicket(), OrderLots(), Ask, 3, clrGold)) {
            Print("OrderClose failed to close with error #",GetLastError());
          }
        }
      }
    }
  }  
}

double getMinBuyBalancePotentialProfitRatio() {
  if (TrMinBalancePotentialProfitRatio > 0) {
    return TrMinBalancePotentialProfitRatio;
  } else {
    return (Buys + BuyStops)<=6? 30 + 5 * Buys : 60;
  }
}

double getMinSellBalancePotentialProfitRatio() {
  if (TrMinBalancePotentialProfitRatio > 0) {
    return TrMinBalancePotentialProfitRatio;
  } else {
    return (Sells + SellStops)<=6? 30 + 5 * Sells : 60;
  }
}

double getBuyPotentialProfit(double LowerPrice) {
  double pp = 0;
  int TotalOrders = OrdersTotal();
  for(int i = TotalOrders - 1; i >= 0 ; i --) {  
    if(OrderSelect(i,SELECT_BY_POS)==false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      continue;
    }
    if (OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || 
       (OrderType() != OP_BUY && OrderType() != OP_BUYSTOP)) {
      continue;
    }
    pp += priceToPips(OrderOpenPrice() - LowerPrice) * OrderLots() * PIPS_TO_PRICE_FACTOR;
  }
  return pp;  
}

double getSellPotentialProfit(double HigerPrice) {
  double pp = 0;
  int TotalOrders = OrdersTotal();
  for(int i = TotalOrders - 1; i >= 0 ; i --) {  
    if(OrderSelect(i,SELECT_BY_POS)==false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      continue;
    }
    if (OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || 
       (OrderType() != OP_SELL && OrderType() != OP_SELLSTOP)) {
      continue;
    }
    pp += priceToPips(HigerPrice - OrderOpenPrice()) * OrderLots() * PIPS_TO_PRICE_FACTOR;
  }
  return pp;  
}

bool closeBuyTrending() {
  minBPP = getMinBuyBalancePotentialProfitRatio(); 
  switch (TrCloseMethod) {
    case TCM_CROSS_SLOW: return Bid < MaSlowPrice;
    case TCM_CROSS_FAST: return Bid < MaFastPrice;
    case TCM_TREND_SLOW: return SlopeSlow < 0;
    case TCM_TREND_FAST: return SlopeFast < 0;
    case TCM_B_P_RATIO:  return BuyBalanceProfitRatio < TrMinBalanceProfitRatio;
    case TCM_B_PP_RATIO: return BuyBalancePotentialProfitRatio < minBPP;
    case TCM_PROFIT_RANGE: return BuyBalance < TrMinProfit || BuyBalance >= TrMaxProfit;
  }
  return false;
}

bool closeSellTrending() {
  minBPP = getMinSellBalancePotentialProfitRatio(); 
  switch (TrCloseMethod) {
    case TCM_CROSS_SLOW: return Ask > MaSlowPrice;
    case TCM_CROSS_FAST: return Ask > MaFastPrice;
    case TCM_TREND_SLOW: return SlopeSlow > 0;
    case TCM_TREND_FAST: return SlopeFast > 0;
    case TCM_B_P_RATIO:  return SellBalanceProfitRatio < TrMinBalanceProfitRatio;
    case TCM_B_PP_RATIO: return SellBalancePotentialProfitRatio < minBPP;
    case TCM_PROFIT_RANGE: return BuyBalance < TrMinProfit || BuyBalance >= TrMaxProfit;
  }
  return false;
}

double getLotSize(int risk) {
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
  return NormalizeDouble(AccountEquity() / factor,2);
}

Signal getSignal() {
  MaSlowPrice = iMA(Symbol(), MaTimeFrame, MaPeriodsSlow, 0, MODE_SMA,PRICE_CLOSE, 0);
  double ma1 = iMA(Symbol(), MaTimeFrame, MaPeriodsSlow, 0, MODE_SMA,PRICE_CLOSE, 1);
  SlopeSlow = priceToPips(MaSlowPrice-ma1);
  
  MaFastPrice = iMA(Symbol(), MaTimeFrame, MaPeriodsFast, 0, MODE_SMA,PRICE_OPEN, 0);
  double maF1 = iMA(Symbol(), MaTimeFrame, MaPeriodsFast, 0, MODE_SMA,PRICE_OPEN, 1);
  SlopeFast = priceToPips(MaFastPrice-maF1);
  
  MaSuperFastPrice = iMA(Symbol(), MaTimeFrame, 2, 0, MODE_SMMA,PRICE_CLOSE, 0);
  double maSF1 = iMA(Symbol(), MaTimeFrame, 2, 0, MODE_SMMA,PRICE_CLOSE, 1);
  SlopeSuperFast = priceToPips(MaSuperFastPrice-maSF1);
  
  if (SlopeSlow > 1) return UP;
  if (SlopeSlow < -1) return DOWN;
  return SIDE;
}

Trending getCurrentTrending() {
  return trending;
}

void setCurrentTrending(Trending newTrending) {
  if (newTrending == TR_AUTO) {
    trending = TR_NONE;
  } else {
    trending = newTrending;
  }
}

bool isVolatility() {

  bool Collapsing = MathAbs(SlopeSuperFast) > 450;
  if (!Volatility) {
    Volatility = Collapsing;
    return Volatility;
  } else {
    // Si esta en medio dela volatilidad, una desviacion estandar < 0.20  lo saca del estado de volatilidad,
    // siempre y cuando ya no este colapsando o disparado el precio
    if (Collapsing) {
      return Volatility;
    } else {
      double stdDev=iStdDev(Symbol(),MaTimeFrame,10,0,MODE_SMA,PRICE_CLOSE,0);
      Volatility = stdDev > 0.20;
      return Volatility;
    }  
  }  
}

bool canBuy() {
  bool canBuy = BuyEnabled && (trade == TRADE_BUY || trade == TRADE_BOTH);
  if (!canBuy) {
    return false;
  } else {
    if (!BuyFilterVolatility) {
      return true;
    } else {
      return !isVolatility();
    }
  }  
}

bool canSell() {
  bool canSell = SellEnabled && (trade == TRADE_SELL || trade == TRADE_BOTH);
  if (!canSell) {
    return false;
  } else {
    if (!SellFilterVolatility) {
      return true;
    } else {
      return !isVolatility();
    }
  }   
}

void doBuy() {
   if (!canBuy()) {
     return;
   }
   int ticket=OrderSend(Symbol(),OP_BUY,getLotSize(BuyRisk),Ask,3,0,0,CustomComment,MagicNumber,0,clrBlue);
   if(ticket<0) {
      Print("OrderSend failed with error #",GetLastError());
   }
}

void doSell() {
   if (!canSell()) {
     return;
   }
   int ticket=OrderSend(Symbol(),OP_SELL,getLotSize(SellRisk),Bid,3,0,0,CustomComment,MagicNumber,0,clrRed);
   if(ticket<0) {
      Print("OrderSend failed with error #",GetLastError());
   }
}

void doBuyStop(double price) {
   if (!canBuy()) {
     return;
   }
   int ticket=OrderSend(Symbol(),OP_BUYSTOP,getLotSize(BuyRisk),price,3,0,0,CustomComment,MagicNumber,0);
   if(ticket<0) {
      Print("OrderSend failed with error #",GetLastError());
   }
}

void doSellStop(double price) {
   if (!canSell()) {
     return;
   }
   int ticket=OrderSend(Symbol(),OP_SELLSTOP,getLotSize(SellRisk),price,3,0,0,CustomComment,MagicNumber,0);
   if(ticket<0) {
      Print("OrderSend failed with error #",GetLastError());
   }
}

void deleteAll() {
  int TotalOrders = OrdersTotal();
  for(int i = TotalOrders - 1; i >= 0; i--) {
    if(OrderSelect(i,SELECT_BY_POS, MODE_TRADES)==false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      continue;
    }
    if (OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber) {
      continue;
    }
    if (OrderType() == OP_BUYSTOP || OrderType() == OP_SELLSTOP) {
      // Pendings
      if (!OrderDelete(OrderTicket())) {
        Print("OrderDelete FAILED to delete with error #",GetLastError());
      }
    }
  }
}

void closeAll(int OpType, bool skipLessProfitable) {
  int TotalOrders = OrdersTotal();
  for(int i = TotalOrders - 1; i >= 0; i--) {
    if(OrderSelect(i,SELECT_BY_POS,MODE_TRADES)==false) {
      Print("Access open orders failed with error (",GetLastError(),")");
      continue;
    }
    if (OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber) {
      continue;
    }
    if (OpType == OP_BUY && OrderType() == OP_BUY) {
      // Open
      if (skipLessProfitable && OrderProfit() > 0 && OrderProfit() < BuyTargetProfit) {
        continue;
      }
      if (!OrderClose(OrderTicket(), OrderLots(), NormalizeDouble(Bid,Digits), 100, clrGold)) {
        Print("OrderClose FAILED to close with error #",GetLastError());
      }
    }
    if (OpType == OP_SELL && OrderType() == OP_SELL) {
      if (skipLessProfitable && OrderProfit() > 0 && OrderProfit() < SellTargetProfit) {
        continue;
      }

      // Open
      if (!OrderClose(OrderTicket(), OrderLots(), NormalizeDouble(Ask,Digits), 100, clrGold)) {
        Print("OrderClose FAILED to close with error #",GetLastError());
      }
    }
    if (OpType == OP_BUYSTOP && OrderType() == OP_BUYSTOP) {
      // Pendings
      if (!OrderDelete(OrderTicket())) {
        Print("OrderDelete FAILED to delete with error #",GetLastError());
      }
    }
    
    if (OpType == OP_SELLSTOP && OrderType() == OP_SELLSTOP) {
      // Pendings
      if (!OrderDelete(OrderTicket())) {
        Print("OrderDelete FAILED to delete with error #",GetLastError());
      }
    }    
  }
}

bool retraceBuy() {
 double max = Bid;
 int size = ArraySize(Bids);
  for (int i=0; i<size; i++){
    if (Bids[i]>max) {
      max = Bids[i];
    }
  }
  return priceToPips(max - Bid) > RetracePips;
}

bool retraceSell() {
 double min = Bid;
 int size = ArraySize(Bids);
  for (int i=0; i<size; i++){
    if (Bids[i]<min) {
      min = Bids[i];
    }
  }
  return priceToPips(Ask - min) > RetracePips;
}

double priceToPips(double price) {
  return NormalizeDouble(price,Digits)/Point;
}

double pipsToPrice(double pips) {
  return NormalizeDouble(pips*Point,Digits);
}

void updateInfoBox(){
   int i=0;
   setTextInfo(info[i++],"Slope: Slow = "+DoubleToString(SlopeSlow,0)+", Fast = " + DoubleToString(SlopeFast,0)+ " SuperFast = " + DoubleToString(SlopeSuperFast,0));
   setTextInfo(info[i++],"MA Price: S:$"+DoubleToString(MaSlowPrice,Digits)+", F:$" + DoubleToString(MaFastPrice,Digits)+", SF:$" + DoubleToString(MaSuperFastPrice,Digits));
   setTextInfo(info[i++],"Trade = "+EnumToString(trade));
   setTextInfo(info[i++],"Balance = "+DoubleToString(AccountBalance(),2)+", Equity = "+DoubleToString(AccountEquity(),2));
   
   setTextInfo(info[i++],"");
   setTextInfo(info[i++],"     * * * BUY GRID * * *");
   setTextInfo(info[i++],"Enabled = "+IntegerToString(BuyEnabled));
   setTextInfo(info[i++],"Risk = "+EnumToString(BuyRisk)+", Next Lot Size = "+DoubleToString(getLotSize(BuyRisk),2));
   setTextInfo(info[i++],"Close Method = "+EnumToString(BuyProfitCloseMethod));
   setTextInfo(info[i++],"Filter Volatility = "+IntegerToString(BuyFilterVolatility));
   setTextInfo(info[i++],"Target Pips = " + DoubleToString(BuyTakeProfitPips,0)+ ", Profit= $"+DoubleToString(BuyTargetProfit,2));
   setTextInfo(info[i++],"Buys = "+IntegerToString(Buys)+", BuyStops = "+IntegerToString(BuyStops));
   setTextInfo(info[i++],"Balance = $"+DoubleToString(BuyBalance,2));
   setTextInfo(info[i++],"($"+DoubleToString(BuyProfit,2) + ", $"+DoubleToString(BuyLose,2)+") B/P = " + DoubleToString(BuyBalanceProfitRatio,2)+"%");
   setTextInfo(info[i++],"PotPrf = $"+DoubleToString(BuyPotentialProfit,2)+", Bal/PotPrf = "+DoubleToString(BuyBalancePotentialProfitRatio,2)+"%");
   setTextInfo(info[i++],"Grid Buy ("+IntegerToString(BuyWidth)+ " days, "+IntegerToString(BuyHeight)+" pips)");
   setTextInfo(info[i++],"Grid Limit ("+IntegerToString(BuyMaxWidthDays)+ " days, "+IntegerToString(BuyMaxHeightPips)+" pips)");

   setTextInfo(info[i++],"");
   setTextInfo(info[i++],"     * * * SELL GRID * * *");
   setTextInfo(info[i++],"Enabled = "+IntegerToString(SellEnabled));
   setTextInfo(info[i++],"Risk = "+EnumToString(SellRisk)+", Next Lot Size = "+DoubleToString(getLotSize(SellRisk),2));
   setTextInfo(info[i++],"Close Method = "+EnumToString(SellProfitCloseMethod));
   setTextInfo(info[i++],"Filter Volatility = "+IntegerToString(SellFilterVolatility));
   setTextInfo(info[i++],"Target Pips = " + DoubleToString(SellTakeProfitPips,0)+ ", Profit= $"+DoubleToString(SellTargetProfit,2));
   setTextInfo(info[i++],"Sells = "+IntegerToString(Sells)+", SellStops = "+IntegerToString(SellStops));
   setTextInfo(info[i++],"Balance = $"+DoubleToString(SellBalance,2));
   setTextInfo(info[i++],"($"+DoubleToString(SellProfit,2) + ", $"+DoubleToString(SellLose,2)+") B/P = " + DoubleToString(SellBalanceProfitRatio,2)+"%");
   setTextInfo(info[i++],"PotPrf = $"+DoubleToString(SellPotentialProfit,2)+", Bal/PotPrf = "+DoubleToString(SellBalancePotentialProfitRatio,2)+"%");
   setTextInfo(info[i++],"Grid Sell ("+IntegerToString(SellWidth)+ " days, "+IntegerToString(SellHeight)+" pips)");
   setTextInfo(info[i++],"Grid Limit ("+IntegerToString(SellMaxWidthDays)+ " days, "+IntegerToString(SellMaxHeightPips)+" pips)");
   
   setTextInfo(info[i++],"");
   setTextInfo(info[i++],"     * * * TRENDING * * *");
   setTextInfo(info[i++],"Direction = "+EnumToString(trending)+", Close = "+EnumToString(TrCloseMethod));
   setTextInfo(info[i++],"Profit Range Min = "+DoubleToStr(TrMinProfit,2)+", Max = "+DoubleToString(TrMaxProfit,2));
   setTextInfo(info[i++],"Minimum Balance/Profit Ratio = "+DoubleToStr(TrMinBalanceProfitRatio,2));
   setTextInfo(info[i++],"Minimum Balance/Potential Profit Ratio = "+DoubleToStr(minBPP,2));
   setTextInfo(info[i++],"Block Size Pips = "+IntegerToString(TrBlockSizePips));
   
   
}

void setTextInfo(string name, string text) {
   ObjectSetText(name,text,7, "Verdana", clrWhite);
}

void addTag(string tag, color clr) {
  datetime time = TimeCurrent();
  string name = ""+TimeToString(time);
  if(!ObjectCreate(ChartId,name,OBJ_TEXT,SubWindow,time,Ask)) {
      Print("failed to create \"Text\" object! Error code = ",GetLastError());
      return;
   }
   ObjectSetString(ChartId,name,OBJPROP_TEXT,tag);
   ObjectSetString(ChartId,name,OBJPROP_FONT,"Verdana");
   ObjectSetInteger(ChartId,name,OBJPROP_FONTSIZE,8);
   ObjectSetInteger(ChartId,name,OBJPROP_COLOR,clr);
   ObjectSetDouble(ChartId,name,OBJPROP_ANGLE,70);
}