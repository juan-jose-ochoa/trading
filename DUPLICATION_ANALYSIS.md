# Análisis de Duplicación de Código - JO004 v1.10

## Métodos Duplicados (Buy/Sell Pairs)

### 1. `checkBuy()` y `checkSell()`
**Líneas**: 165 cada uno (330 total)
**Duplicación**: ~98% idéntico

**Diferencias clave**:
```mql4
// Buy:
OrderType() == OP_BUY
OrderType() == OP_BUYSTOP
Bid, Ask
HigherPrice, LowerPrice (invertidos)
doBuy(), doBuyStop()

// Sell:
OrderType() == OP_SELL
OrderType() == OP_SELLSTOP
Ask, Bid
LowerPrice, HigherPrice (invertidos)
doSell(), doSellStop()
```

**Refactoring propuesto**:
```mql5
void checkGrid(Direction dir, GridState &state) {
    ENUM_ORDER_TYPE mainType = (dir == DIR_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
    ENUM_ORDER_TYPE stopType = (dir == DIR_BUY) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;
    double currentPrice = (dir == DIR_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    // ... lógica unificada
}
```

### 2. `reduceBuySize()` y `reduceSellSize()`
**Líneas**: 87 cada uno (174 total)
**Duplicación**: 100% idéntico excepto tipos de orden

**Refactoring propuesto**:
```mql5
void reduceGridSize(Direction dir, GridState &state, const GridConfig &config) {
    if (!config.reduceSize) return;

    ENUM_ORDER_TYPE orderType = (dir == DIR_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
    double closePrice = (dir == DIR_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);

    // Lógica unificada...
}
```

### 3. `closeBuyTrending()` y `closeSellTrending()`
**Líneas**: 15 cada uno (30 total)
**Duplicación**: ~95% idéntico

**Diferencias**:
```mql4
// Buy:
return Bid < MaSlowPrice;
return SlopeSlow < 0;
return BuyBalanceProfitRatio < TrMinBalanceProfitRatio;

// Sell:
return Ask > MaSlowPrice;
return SlopeSlow > 0;
return SellBalanceProfitRatio < TrMinBalanceProfitRatio;
```

**Refactoring propuesto**:
```mql5
bool closeTrending(Direction dir, const GridState &state, const TrendData &trend) {
    double price = (dir == DIR_BUY) ? bid : ask;
    int slopeSign = (dir == DIR_BUY) ? -1 : 1;

    switch (TrCloseMethod) {
        case TCM_CROSS_SLOW:
            return (dir == DIR_BUY) ? (price < trend.maSlowPrice) : (price > trend.maSlowPrice);
        case TCM_TREND_SLOW:
            return trend.slopeSlow * slopeSign < 0;
        // ...
    }
}
```

### 4. `retraceBuy()` y `retraceSell()`
**Líneas**: 11 cada uno (22 total)
**Duplicación**: 100% idéntico excepto comparación

**Refactoring propuesto**:
```mql5
bool checkRetrace(Direction dir, const double[] &bidHistory, double retracePips) {
    double current = (dir == DIR_BUY) ? bid : ask;
    double extreme = current;

    for (int i = 0; i < ArraySize(bidHistory); i++) {
        if (dir == DIR_BUY) {
            if (bidHistory[i] > extreme) extreme = bidHistory[i];
        } else {
            if (bidHistory[i] < extreme) extreme = bidHistory[i];
        }
    }

    double movement = MathAbs(priceToPips(extreme - current));
    return movement > retracePips;
}
```

### 5. `getBuyPotentialProfit()` y `getSellPotentialProfit()`
**Líneas**: 18 cada uno (36 total)
**Duplicación**: ~95% idéntico

**Refactoring propuesto**:
```mql5
double getPotentialProfit(Direction dir, double referencePrice) {
    double pp = 0;

    for (int i = PositionsTotal() - 1; i >= 0; i--) {
        if (PositionSelectByIndex(i)) {
            if (PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
            if (PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;

            ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
            ENUM_POSITION_TYPE expectedType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

            if (type == expectedType) {
                double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
                double lots = PositionGetDouble(POSITION_VOLUME);
                double priceDiff = (dir == DIR_BUY) ? (openPrice - referencePrice) : (referencePrice - openPrice);
                pp += priceToPips(priceDiff) * lots * PIPS_TO_PRICE_FACTOR;
            }
        }
    }

    return pp;
}
```

### 6. `getMinBuyBalancePotentialProfitRatio()` y `getMinSellBalancePotentialProfitRatio()`
**Líneas**: 8 cada uno (16 total)
**Duplicación**: 100% idéntico

**Refactoring propuesto**:
```mql5
double getMinBalancePotentialProfitRatio(const GridState &state) {
    if (TrMinBalancePotentialProfitRatio > 0) {
        return TrMinBalancePotentialProfitRatio;
    }

    int totalPositions = state.positions + state.pendingOrders;
    return (totalPositions <= 6) ? (30 + 5 * state.positions) : 60;
}
```

### 7. `canBuy()` y `canSell()`
**Líneas**: 15 cada uno (30 total)
**Duplicación**: 100% idéntico

**Refactoring propuesto**:
```mql5
bool canTrade(Direction dir, bool enabled, Trade trade, bool filterVolatility) {
    Trade requiredTrade = (dir == DIR_BUY) ? TRADE_BUY : TRADE_SELL;

    bool tradeAllowed = enabled && (trade == requiredTrade || trade == TRADE_BOTH);
    if (!tradeAllowed) return false;

    if (!filterVolatility) return true;

    return !isVolatility();
}
```

### 8. `doBuy()`, `doSell()`, `doBuyStop()`, `doSellStop()`
**Líneas**: 10 cada uno (40 total)
**Duplicación**: ~90% idéntico

**Refactoring propuesto** (MT5):
```mql5
class CTradeExecutor {
public:
    bool OpenPosition(Direction dir, double lots, string comment) {
        if (!canTrade(dir, ...)) return false;

        ENUM_ORDER_TYPE type = (dir == DIR_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
        double price = (dir == DIR_BUY) ?
            SymbolInfoDouble(_Symbol, SYMBOL_ASK) :
            SymbolInfoDouble(_Symbol, SYMBOL_BID);

        return trade.PositionOpen(_Symbol, type, lots, price, 0, 0, comment);
    }

    bool PlacePendingOrder(Direction dir, double price, double lots, string comment) {
        if (!canTrade(dir, ...)) return false;

        ENUM_ORDER_TYPE type = (dir == DIR_BUY) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;
        return trade.OrderOpen(_Symbol, type, lots, 0, price, 0, 0, ORDER_TIME_GTC, 0, comment);
    }
};
```

---

## Resumen de Duplicación

| Par de Métodos | Líneas Duplicadas | % Idéntico | Prioridad Refactor |
|----------------|-------------------|------------|-------------------|
| checkBuy/checkSell | 330 | 98% | ⭐⭐⭐ CRÍTICO |
| reduceBuySize/reduceSellSize | 174 | 100% | ⭐⭐⭐ CRÍTICO |
| getBuyPotentialProfit/getSellPotentialProfit | 36 | 95% | ⭐⭐ ALTA |
| closeBuyTrending/closeSellTrending | 30 | 95% | ⭐⭐ ALTA |
| canBuy/canSell | 30 | 100% | ⭐⭐ ALTA |
| retraceBuy/retraceSell | 22 | 100% | ⭐ MEDIA |
| getMinBuy.../getMinSell... | 16 | 100% | ⭐ MEDIA |
| doBuy/doSell/doBuyStop/doSellStop | 40 | 90% | ⭐⭐ ALTA |

**Total líneas duplicadas**: ~678 líneas
**Reducción estimada después de refactoring**: ~340 líneas (50%)

---

## Nuevas Estructuras Propuestas

### Direction Enum
```mql5
enum Direction {
    DIR_BUY,
    DIR_SELL
};
```

### GridState Struct
```mql5
struct GridState {
    // Counters
    int positions;
    int pendingOrders;

    // Prices
    double higherPrice;
    double lowerPrice;
    double absoluteExtremePrice;

    // Financials
    double balance;
    double profit;
    double loss;
    double balanceProfitRatio;
    double potentialProfit;
    double balancePotentialProfitRatio;
    double targetProfit;
    double expectedGridProfit;

    // Grid dimensions
    int width;  // days
    int height; // pips

    // Oldest position
    datetime olderTime;
    ulong olderTicket;

    void Reset() {
        positions = 0;
        pendingOrders = 0;
        profit = 0;
        loss = 0;
        balance = 0;
        // ...
    }
};
```

### GridConfig Struct
```mql5
struct GridConfig {
    bool enabled;
    Risk risk;
    double takeProfitPips;
    int maxHeightPips;
    int maxWidthDays;
    CloseMethod profitCloseMethod;
    bool filterVolatility;
    bool ask50PctMoreOnTrending;
    bool reduceSize;
};
```

### TrendData Struct
```mql5
struct TrendData {
    double slopeSlow;
    double slopeFast;
    double slopeSuperFast;
    double maSlowPrice;
    double maFastPrice;
    double maSuperFastPrice;
    Signal signal;
    Trade trade;
    Trending trending;
};
```

---

## Beneficios del Refactoring

1. **Reducción de código**: 1050 → ~550 líneas (-47%)
2. **Mantenibilidad**: Un bug fix se aplica a ambas direcciones
3. **Testing**: Testeas una función para ambos casos
4. **Legibilidad**: Más claro ver la lógica de negocio
5. **Extensibilidad**: Fácil agregar nueva dirección (e.g., neutral)

---

## Orden de Implementación

### Prioridad 1 (Más impacto):
1. `checkBuy/checkSell` → `checkGrid()`
2. `reduceBuySize/reduceSellSize` → `reduceGridSize()`

### Prioridad 2:
3. `doBuy/doSell/doBuyStop/doSellStop` → `CTradeExecutor` class
4. `getBuyPotentialProfit/getSellPotentialProfit` → `getPotentialProfit()`
5. `closeBuyTrending/closeSellTrending` → `closeTrending()`

### Prioridad 3:
6. `canBuy/canSell` → `canTrade()`
7. `retraceBuy/retraceSell` → `checkRetrace()`
8. `getMinBuy.../getMinSell...` → `getMinBalancePotentialProfitRatio()`
