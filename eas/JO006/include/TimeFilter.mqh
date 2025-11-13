//+------------------------------------------------------------------+
//|                                                   TimeFilter.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|                    Trading hours filter for optimal liquidity    |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

//+------------------------------------------------------------------+
//| Time Filter - Allow trading only during specified hours         |
//+------------------------------------------------------------------+
class CTimeFilter {
private:
    int m_startHour;
    int m_endHour;

public:
    //+------------------------------------------------------------------+
    //| Constructor                                                       |
    //+------------------------------------------------------------------+
    CTimeFilter(int startHour = 8, int endHour = 16) {
        m_startHour = startHour;
        m_endHour = endHour;
    }

    //+------------------------------------------------------------------+
    //| Set trading hours                                                 |
    //+------------------------------------------------------------------+
    void SetHours(int startHour, int endHour) {
        m_startHour = startHour;
        m_endHour = endHour;
    }

    //+------------------------------------------------------------------+
    //| Check if current time is within trading hours                   |
    //+------------------------------------------------------------------+
    bool IsWithinTradingHours() {
        MqlDateTime timeStruct;
        datetime currentTime = TimeCurrent();
        TimeToStruct(currentTime, timeStruct);
        int currentHour = timeStruct.hour;

        return (currentHour >= m_startHour && currentHour < m_endHour);
    }

    //+------------------------------------------------------------------+
    //| Get trading session status string                                |
    //+------------------------------------------------------------------+
    string GetSessionStatus() {
        if (IsWithinTradingHours()) {
            return "ACTIVE";
        } else {
            return "CLOSED";
        }
    }

    //+------------------------------------------------------------------+
    //| Get hours string for display                                     |
    //+------------------------------------------------------------------+
    string GetHoursString() {
        return StringFormat("%02d:00-%02d:00", m_startHour, m_endHour);
    }
};
