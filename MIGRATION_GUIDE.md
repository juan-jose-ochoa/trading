# Guía de Migración MT4 → MT5
## JO004 v1.10 → v2.00

---

## 📊 Resumen de Cambios

### Estadísticas
- **Reducción de código**: 1050 líneas → ~600 líneas (-43%)
- **Archivos**: 1 monolítico → 5 modulares
- **Duplicación eliminada**: ~678 líneas consolidadas
- **Nuevas clases**: 3 (CTradeExecutor, CGridManager, CTrendingManager)
- **Nuevas estructuras**: 5 (GridConfig, GridState, TrendData, TrendingConfig, EAConfig)

---

## 🗂️ Nueva Estructura de Archivos

```
eas/
├── JO004_MT5.mq5                  # Archivo principal (v2.00)
├── JO004 - Dev-1.10.mq4          # Original MT4 (v1.10)
└── include/                       # Módulos
    ├── Config.mqh                 # Configuración y estructuras
    ├── TradeExecutor.mqh          # Gestión de órdenes MT5
    ├── GridManager.mqh            # Lógica de grids consolidada
    └── TrendingManager.mqh        # Análisis de tendencias
```

---

## 🔄 Cambios Principales MT4 → MT5

### 1. Sistema de Órdenes

#### MT4 (Antiguo):
```mql4
int ticket = OrderSend(Symbol(), OP_BUY, lots, Ask, 3, 0, 0, comment, MagicNumber, 0, clrBlue);
OrderClose(OrderTicket(), OrderLots(), Bid, 3, clrGold);
```

#### MT5 (Nuevo):
```mql5
CTrade trade;
trade.PositionOpen(_Symbol, ORDER_TYPE_BUY, lots, Ask, 0, 0, comment);
trade.PositionClose(ticket, 100);
```

**Implementado en**: `TradeExecutor.mqh` → clase `CTradeExecutor`

### 2. Lectura de Posiciones

#### MT4 (Antiguo):
```mql4
for(int i = OrdersTotal() - 1; i >= 0; i--) {
    if(OrderSelect(i, SELECT_BY_POS) == false) continue;
    if(OrderSymbol() != Symbol()) continue;
    if(OrderType() == OP_BUY) {
        double profit = OrderProfit();
        // ...
    }
}
```

#### MT5 (Nuevo):
```mql5
for(int i = PositionsTotal() - 1; i >= 0; i--) {
    if(!PositionSelectByIndex(i)) continue;
    if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
    if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) {
        double profit = PositionGetDouble(POSITION_PROFIT);
        // ...
    }
}
```

**Implementado en**: `GridManager.mqh` → método `UpdateGridMetrics()`

### 3. Información de Mercado

#### MT4 (Antiguo):
```mql4
double tickValue = MarketInfo(Symbol(), MODE_TICKVALUE);
double lotSize = MarketInfo(Symbol(), MODE_LOTSIZE);
double point = Point;
int digits = Digits;
```

#### MT5 (Nuevo):
```mql5
double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
double lotSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
double point = _Point;
int digits = _Digits;
```

**Implementado en**: `Config.mqh` → struct `EAConfig.Init()`

---

## 🎯 Refactoring - Eliminación de Duplicación

### Antes: 9 Pares de Métodos Duplicados

| Método MT4 (Buy) | Método MT4 (Sell) | Método MT5 (Consolidado) |
|------------------|-------------------|--------------------------|
| `checkBuy()` | `checkSell()` | `CGridManager::CheckGrid(Direction dir)` |
| `reduceBuySize()` | `reduceSellSize()` | `CGridManager::ReduceGridSize(Direction dir)` |
| `closeBuyTrending()` | `closeSellTrending()` | `CTrendingManager::ShouldCloseTrending(Direction dir)` |
| `retraceBuy()` | `retraceSell()` | `CGridManager::CheckRetrace(Direction dir)` |
| `getBuyPotentialProfit()` | `getSellPotentialProfit()` | `CGridManager::CalculatePotentialProfit(Direction dir)` |
| `canBuy()` | `canSell()` | `CTrendingManager::CanTrade(Direction dir)` |
| `doBuy()` | `doSell()` | `CTradeExecutor::OpenPosition(Direction dir)` |
| `doBuyStop()` | `doSellStop()` | `CTradeExecutor::PlacePendingOrder(Direction dir)` |
| `getMinBuy...()` | `getMinSell...()` | `CTrendingManager::GetMinBalancePotentialProfitRatio()` |

### Nuevo Enum: Direction

```mql5
enum Direction {
    DIR_BUY,
    DIR_SELL
};
```

**Ventaja**: Un solo método para ambas direcciones, eliminando 678 líneas de código duplicado.

---

## 📦 Nuevas Estructuras de Datos

### 1. GridState
Reemplaza 20+ variables globales individuales:

```mql5
// MT4 (Antiguo):
int Buys, BuyStops;
double BuyBalance, BuyProfit, BuyLose;
int BuyWidth, BuyHeight;
// ... 20+ variables más

// MT5 (Nuevo):
GridState g_buyState;
g_buyState.positions;         // Antes: Buys
g_buyState.pendingOrders;     // Antes: BuyStops
g_buyState.balance;           // Antes: BuyBalance
// ... todo consolidado en una estructura
```

### 2. GridConfig
Parámetros de configuración del grid:

```mql5
GridConfig g_buyConfig;
g_buyConfig.enabled = BuyEnabled;
g_buyConfig.risk = BuyRisk;
g_buyConfig.takeProfitPips = BuyTakeProfitPips;
// ... todos los parámetros consolidados
```

### 3. TrendData
Estado de análisis de tendencias:

```mql5
TrendData g_trendData;
g_trendData.slopeSlow;
g_trendData.slopeFast;
g_trendData.signal;
g_trendData.trade;
g_trendData.trending;
```

---

## 🔍 Comparación Detallada

### Método: checkBuy/checkSell → CheckGrid

#### MT4 v1.10 (checkBuy):
```mql4
void checkBuy() {
    double HigherPrice = NULL;
    double LowerPrice = NULL;
    // ... 165 líneas de código
    // Todo específico para BUY
}

void checkSell() {
    double HigherPrice = NULL;
    double LowerPrice = NULL;
    // ... 165 líneas CASI IDÉNTICAS
    // Todo específico para SELL
}
```
**Total**: 330 líneas

#### MT5 v2.00 (CheckGrid):
```mql5
void CheckGrid(Direction dir, GridState &state, const GridConfig &config, const TrendData &trend, bool canTrade) {
    UpdateGridMetrics(dir, state, config);

    // Calcula precios según dirección
    double currentPrice = (dir == DIR_BUY) ?
        SymbolInfoDouble(_Symbol, SYMBOL_BID) :
        SymbolInfoDouble(_Symbol, SYMBOL_ASK);

    // Lógica unificada para ambas direcciones
    // ...
}
```
**Total**: ~150 líneas (una sola función para ambas direcciones)

**Reducción**: 330 → 150 líneas (-55%)

---

## 🚀 Mejoras de Código

### 1. Constantes en Lugar de Magic Numbers

#### Antes:
```mql4
if (Buys + BuyStops < 3) return;
if (MathAbs(SlopeSuperFast) > 450) volatility = true;
if (stdDev > 0.20) volatility = true;
```

#### Después:
```mql5
const int MIN_POSITIONS_FOR_REDUCE = 3;
const double VOLATILITY_SLOPE_THRESHOLD = 450.0;
const double STDDEV_VOLATILITY_THRESHOLD = 0.20;

if (state.positions + state.pendingOrders < MIN_POSITIONS_FOR_REDUCE) return;
if (MathAbs(trend.slopeSuperFast) > VOLATILITY_SLOPE_THRESHOLD) trend.volatility = true;
if (stdDev > STDDEV_VOLATILITY_THRESHOLD) trend.volatility = true;
```

### 2. Encapsulación en Clases

#### Antes (MT4):
```mql4
// Variables globales dispersas
int Buys, Sells;
double BuyBalance, SellBalance;

// Funciones sueltas
void checkBuy() { ... }
void checkSell() { ... }
```

#### Después (MT5):
```mql5
// Todo encapsulado en clases
class CGridManager {
private:
    EAConfig* m_config;
    CTradeExecutor* m_executor;

public:
    void CheckGrid(Direction dir, GridState &state, ...) { ... }
    void ReduceGridSize(Direction dir, ...) { ... }
};
```

### 3. Separación de Responsabilidades

| Responsabilidad | MT4 v1.10 | MT5 v2.00 |
|----------------|-----------|-----------|
| Ejecución de órdenes | Mezclado en checkBuy/checkSell | `CTradeExecutor` |
| Lógica de grid | Mezclado en OnTick | `CGridManager` |
| Análisis de tendencias | Mezclado en OnTick | `CTrendingManager` |
| Configuración | Variables dispersas | Structs en `Config.mqh` |
| Main loop | OnTick (250+ líneas) | OnTick (80 líneas) |

---

## ⚙️ Cómo Usar el Nuevo Código

### 1. Compilación

```bash
# En MetaEditor MT5:
File → Open → JO004_MT5.mq5
Compile (F7)
```

**Nota**: Asegúrate de que la carpeta `include/` esté en el mismo directorio que `JO004_MT5.mq5`.

### 2. Parámetros de Entrada

Los parámetros son **idénticos** a la versión MT4:

```
MagicNumber = 1024256
MaPeriodsSlow = 160
MaPeriodsFast = 26
...
BuyEnabled = false
BuyRisk = LOW
...
```

**NO necesitas cambiar tus configuraciones**.

### 3. Backtesting

1. Abre Strategy Tester en MT5
2. Selecciona `JO004_MT5`
3. Configura parámetros (mismos que en MT4)
4. Run

### 4. Live Trading

1. Arrastra `JO004_MT5` al gráfico
2. Configura inputs
3. Habilita AutoTrading

---

## 🐛 Testing y Validación

### Checklist de Pruebas

- [ ] Compila sin errores en MT5
- [ ] Backtesting funciona (Strategy Tester)
- [ ] Abre posiciones BUY correctamente
- [ ] Abre posiciones SELL correctamente
- [ ] Cierra con profit en modo normal
- [ ] Entra en modo trending automáticamente
- [ ] Sale de modo trending correctamente
- [ ] ReduceSize funciona
- [ ] Overflow cierra posición más vieja
- [ ] Filtro de volatilidad funciona
- [ ] Info box se muestra correctamente

### Comparación MT4 vs MT5

Para validar que la migración es correcta:

1. **Mismo período**: Ej. Enero 2024
2. **Mismos parámetros**: Usar exactamente los mismos inputs
3. **Mismos símbolos**: EURUSD
4. **Comparar resultados**:
   - Número de trades
   - Win rate
   - Profit/Loss
   - Drawdown máximo

**Expectativa**: Resultados deben ser ~95% similares (pequeñas diferencias por diferencias en precios/spreads de MT4 vs MT5).

---

## 📝 Notas Importantes

### Diferencias MT4 vs MT5

1. **Hedging**: Por defecto MT5 usa "netting" (posiciones se compensan). Este EA requiere "hedging" habilitado en MT5.
   - Ve a: Tools → Options → Expert Advisors → Allow hedging

2. **Símbolos**: Algunos brokers usan nombres diferentes:
   - MT4: `EURUSD`
   - MT5: Puede ser `EURUSD`, `EURUSDm`, `EURUSD.raw`, etc.
   - Ajusta según tu broker

3. **Pending Orders**: Los tipos de órdenes pendientes cambiaron ligeramente. El código ya está adaptado.

### Ventajas de la Nueva Versión

✅ **Menos bugs**: Código duplicado = 2x posibilidad de bugs. Ahora código único.

✅ **Más fácil de mantener**: Cambio en un lugar se aplica a buy y sell.

✅ **Más rápido**: Menos código = ejecución más rápida.

✅ **Más testeable**: Módulos separados se pueden testear independientemente.

✅ **Mejor documentación**: Estructuras claras con nombres descriptivos.

### Desventajas / Trade-offs

⚠️ **Curva de aprendizaje**: Si quieres modificar, necesitas entender la nueva estructura.

⚠️ **Más archivos**: 1 archivo → 5 archivos (pero mucho más organizados).

---

## 🔧 Modificaciones Futuras

### Agregar Nueva Estrategia

**Antes (MT4)**: Modificar checkBuy() y checkSell() (330 líneas).

**Ahora (MT5)**: Modificar `CGridManager::CheckGrid()` (una sola función).

### Cambiar Lógica de Trending

**Antes (MT4)**: Modificar closeBuyTrending() y closeSellTrending().

**Ahora (MT5)**: Modificar `CTrendingManager::ShouldCloseTrending()`.

### Agregar Nuevo Indicador

1. Añadir campo en `TrendData` struct (`Config.mqh`)
2. Calcular en `CTrendingManager::UpdateSignals()` (`TrendingManager.mqh`)
3. Usar en lógica de decisión

---

## 📚 Recursos

- **MT5 Documentation**: https://www.mql5.com/en/docs
- **MT4 to MT5 Migration Guide**: https://www.mql5.com/en/articles/81
- **Original EA**: `JO004 - Dev-1.10.mq4` (mantener para referencia)
- **Análisis de duplicación**: `DUPLICATION_ANALYSIS.md`

---

## ✅ Próximos Pasos Recomendados

1. **Compilar** el EA en MT5
2. **Backtest** en Strategy Tester (período corto primero)
3. **Comparar** resultados con MT4 v1.10
4. **Demo testing** (1-2 semanas)
5. **Forward testing** en cuenta demo
6. **Live** con capital limitado cuando esté validado

---

## 🆘 Troubleshooting

### Error: "Cannot open include file 'include/Config.mqh'"
**Solución**: Asegúrate de que la carpeta `include/` está en el mismo directorio que `JO004_MT5.mq5`.

### Error: "Hedging not allowed"
**Solución**: Tools → Options → Expert Advisors → Enable "Allow hedging"

### Resultados muy diferentes entre MT4 y MT5
**Posibles causas**:
- Spreads diferentes
- Datos históricos diferentes
- Nombre de símbolo diferente
- Configuración de cuenta diferente (hedging vs netting)

### EA no abre posiciones
**Verificar**:
- BuyEnabled o SellEnabled = true
- AutoTrading habilitado
- Fondos suficientes
- No hay errores en el log

---

**Versión**: 2.00
**Fecha**: Noviembre 2025
**Autor**: Juan Jose Ochoa
**Migración**: MT4 v1.10 → MT5 v2.00
