//+------------------------------------------------------------------+
//|                                                 ZoneManager.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|        Handles zone-based triangular potential profit system      |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include "Config.mqh"

//+------------------------------------------------------------------+
//| Zone enumeration - 7 zones based on triangular potential         |
//+------------------------------------------------------------------+
enum GridZone {
    ZONE_D,        // balance < -maxLoss (PROHIBIDO - pérdidas excesivas)
    ZONE_C,        // -maxLoss <= balance < 0 (pérdidas permitidas)
    ZONE_B,        // 0 <= balance < n×TP (ganancia lineal mínima)
    ZONE_A_MINUS,  // n×TP <= balance < umbralAPlus×TP (ganancia media-baja)
    ZONE_A_PLUS,   // umbralAPlus×TP <= balance < umbralAA×TP (ganancia media-alta)
    ZONE_AA,       // umbralAA×TP <= balance < umbralAAA×TP (alta ganancia)
    ZONE_AAA       // balance >= umbralAAA×TP (ganancia máxima potencial)
};

//+------------------------------------------------------------------+
//| Zone Manager class - Tracks and evaluates zone transitions       |
//+------------------------------------------------------------------+
class CZoneManager {
private:
    GridZone          m_lastZoneBuy;
    GridZone          m_lastZoneSell;
    bool              m_isFirstMatureBuy;
    bool              m_isFirstMatureSell;

    // Track last logged zone to avoid flooding logs
    GridZone          m_lastLoggedZoneBuy;
    GridZone          m_lastLoggedZoneSell;

    //+------------------------------------------------------------------+
    //| Calculate umbral AAA: Triangular potential = n×(n+1)/2          |
    //+------------------------------------------------------------------+
    double GetUmbralAAA(int n) {
        return n * (n + 1) / 2.0;
    }

    //+------------------------------------------------------------------+
    //| Calculate umbral AA: 2/3 of triangular potential                 |
    //+------------------------------------------------------------------+
    double GetUmbralAA(int n) {
        return n * (n + 1) / 3.0;
    }

    //+------------------------------------------------------------------+
    //| Calculate umbral A+: Average between AA and B thresholds         |
    //+------------------------------------------------------------------+
    double GetUmbralAPlus(int n) {
        return n * (n + 4) / 6.0;
    }

    //+------------------------------------------------------------------+
    //| Calculate umbral B: Linear profit (n positions × TP each)        |
    //+------------------------------------------------------------------+
    double GetUmbralB(int n) {
        return (double)n;
    }

public:
    //+------------------------------------------------------------------+
    //| Constructor                                                       |
    //+------------------------------------------------------------------+
    CZoneManager() {
        m_lastZoneBuy = ZONE_C;
        m_lastZoneSell = ZONE_C;
        m_isFirstMatureBuy = true;
        m_isFirstMatureSell = true;
        m_lastLoggedZoneBuy = ZONE_C;
        m_lastLoggedZoneSell = ZONE_C;
    }

    //+------------------------------------------------------------------+
    //| Get current zone based on balance and potential profit           |
    //| Only logs when zone changes to avoid flooding                     |
    //+------------------------------------------------------------------+
    GridZone GetCurrentZone(Direction dir, double balance, int positions, double targetProfit, double maxLoss) {
        // No positions = neutral
        if (positions <= 0) {
            return ZONE_B;
        }

        // Zone D: Pérdidas excesivas (PROHIBIDO)
        if (balance < -maxLoss) {
            return ZONE_D;
        }

        // Zone C: Pérdidas permitidas
        if (balance < 0) {
            return ZONE_C;
        }

        // n = number of complete steps/escalones (positions - 1)
        // With 3 positions you have 2 complete steps
        int n = positions - 1;

        // Calculate normalized balance (in units of targetProfit)
        double normalizedBalance = balance / targetProfit;

        // Get thresholds (normalized) - formulas use n as escalones
        double umbralB = GetUmbralB(n);
        double umbralAPlus = GetUmbralAPlus(n);
        double umbralAA = GetUmbralAA(n);
        double umbralAAA = GetUmbralAAA(n);

        // Determine zone
        GridZone resultZone;
        if (normalizedBalance >= umbralAAA) {
            resultZone = ZONE_AAA;
        }
        else if (normalizedBalance >= umbralAA) {
            resultZone = ZONE_AA;
        }
        else if (normalizedBalance >= umbralAPlus) {
            resultZone = ZONE_A_PLUS;
        }
        else if (normalizedBalance >= umbralB) {
            resultZone = ZONE_A_MINUS;
        }
        else {
            resultZone = ZONE_B;
        }

        // Only log when zone changes
        GridZone lastLogged = (dir == DIR_BUY) ? m_lastLoggedZoneBuy : m_lastLoggedZoneSell;
        if (resultZone != lastLogged) {
            PrintFormat("[ZONE-CALC] %s: pos=%d escalones=%d bal=%.2f TP=%.2f | norm=%.4f | Zone=%s",
                        (dir == DIR_BUY) ? "BUY" : "SELL",
                        positions, n, balance, targetProfit, normalizedBalance,
                        ZoneToString(resultZone));

            // Update last logged zone
            if (dir == DIR_BUY) {
                m_lastLoggedZoneBuy = resultZone;
            } else {
                m_lastLoggedZoneSell = resultZone;
            }
        }

        return resultZone;
    }

    //+------------------------------------------------------------------+
    //| Check if zone transition is allowed                              |
    //+------------------------------------------------------------------+
    bool IsAllowedTransition(GridZone from, GridZone to) {
        // No degradation allowed
        if (to >= from) return true;

        // Exception: AAA → AA is allowed
        if (from == ZONE_AAA && to == ZONE_AA) return true;

        return false;
    }

    //+------------------------------------------------------------------+
    //| Check if should close grid based on no-degradation rule          |
    //| Returns: true if grid should close due to zone degradation       |
    //+------------------------------------------------------------------+
    bool ShouldCloseGrid(Direction dir, GridZone currentZone, const GridState &state) {
        GridZone lastZone = (dir == DIR_BUY) ? m_lastZoneBuy : m_lastZoneSell;

        // First evaluation (no history)
        if (state.positions == 0) {
            return false;
        }

        // Check if transition is allowed
        if (!IsAllowedTransition(lastZone, currentZone)) {
            PrintFormat("[ZONE-DEGRADATION] %s grid: %s → %s (positions=%d, balance=%.2f) - CLOSING",
                        (dir == DIR_BUY) ? "BUY" : "SELL",
                        ZoneToString(lastZone), ZoneToString(currentZone),
                        state.positions, state.balance);
            return true;
        }

        // Log AAA→AA transitions
        if (lastZone == ZONE_AAA && currentZone == ZONE_AA) {
            PrintFormat("[ZONE] %s grid: AAA→AA transition allowed (positions=%d, balance=%.2f)",
                        (dir == DIR_BUY) ? "BUY" : "SELL", state.positions, state.balance);
        }

        return false;
    }

    //+------------------------------------------------------------------+
    //| Update tracked zone after grid changes                           |
    //+------------------------------------------------------------------+
    void UpdateZone(Direction dir, GridZone newZone) {
        if (dir == DIR_BUY) {
            m_lastZoneBuy = newZone;
        } else {
            m_lastZoneSell = newZone;
        }
    }

    //+------------------------------------------------------------------+
    //| Reset zone tracking (after closing grid)                         |
    //+------------------------------------------------------------------+
    void ResetZone(Direction dir) {
        if (dir == DIR_BUY) {
            m_lastZoneBuy = ZONE_C;
            m_isFirstMatureBuy = true;
            m_lastLoggedZoneBuy = ZONE_C;
        } else {
            m_lastZoneSell = ZONE_C;
            m_isFirstMatureSell = true;
            m_lastLoggedZoneSell = ZONE_C;
        }
    }

    //+------------------------------------------------------------------+
    //| Mark grid as in incubation (< 3 positions)                       |
    //+------------------------------------------------------------------+
    void MarkIncubation(Direction dir) {
        if (dir == DIR_BUY) {
            m_isFirstMatureBuy = true;
        } else {
            m_isFirstMatureSell = true;
        }
    }

    //+------------------------------------------------------------------+
    //| Check if this is first mature evaluation (just left incubation)  |
    //+------------------------------------------------------------------+
    bool IsFirstMatureEvaluation(Direction dir) {
        return (dir == DIR_BUY) ? m_isFirstMatureBuy : m_isFirstMatureSell;
    }

    //+------------------------------------------------------------------+
    //| Clear first mature flag after initialization                     |
    //+------------------------------------------------------------------+
    void ClearFirstMature(Direction dir) {
        if (dir == DIR_BUY) {
            m_isFirstMatureBuy = false;
        } else {
            m_isFirstMatureSell = false;
        }
    }

    //+------------------------------------------------------------------+
    //| Get last zone for a direction                                    |
    //+------------------------------------------------------------------+
    GridZone GetLastZone(Direction dir) {
        return (dir == DIR_BUY) ? m_lastZoneBuy : m_lastZoneSell;
    }

    //+------------------------------------------------------------------+
    //| Convert zone to string for logging                               |
    //+------------------------------------------------------------------+
    string ZoneToString(GridZone zone) {
        switch (zone) {
            case ZONE_AAA:     return "AAA";
            case ZONE_AA:      return "AA";
            case ZONE_A_PLUS:  return "A+";
            case ZONE_A_MINUS: return "A-";
            case ZONE_B:       return "B";
            case ZONE_C:       return "C";
            case ZONE_D:       return "D";
            default:           return "UNKNOWN";
        }
    }

    //+------------------------------------------------------------------+
    //| Get zone thresholds for display                                  |
    //+------------------------------------------------------------------+
    void GetZoneThresholds(int positions, double targetProfit,
                           double &thresholdAAA, double &thresholdAA,
                           double &thresholdAPlus, double &thresholdB) {
        if (positions <= 0) {
            thresholdAAA = 0;
            thresholdAA = 0;
            thresholdAPlus = 0;
            thresholdB = 0;
            return;
        }

        // n = number of complete steps/escalones (positions - 1)
        int n = positions - 1;

        thresholdAAA = GetUmbralAAA(n) * targetProfit;
        thresholdAA = GetUmbralAA(n) * targetProfit;
        thresholdAPlus = GetUmbralAPlus(n) * targetProfit;
        thresholdB = GetUmbralB(n) * targetProfit;
    }

    //+------------------------------------------------------------------+
    //| Get zone description for info box                                |
    //+------------------------------------------------------------------+
    string GetZoneDescription(GridZone zone) {
        switch (zone) {
            case ZONE_AAA:     return "Potencial Maximo";
            case ZONE_AA:      return "Alta Ganancia";
            case ZONE_A_PLUS:  return "Ganancia Media+";
            case ZONE_A_MINUS: return "Ganancia Media-";
            case ZONE_B:       return "Ganancia Minima";
            case ZONE_C:       return "Perdidas Permitidas";
            case ZONE_D:       return "PROHIBIDO - Perdidas Excesivas";
            default:           return "Desconocido";
        }
    }
};
