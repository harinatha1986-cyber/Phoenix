//+------------------------------------------------------------------+
//|                                                SessionFilter.mqh |
//|                                  Copyright 2026, Phoenix Gold AI |
//|                                       https://www.google.com/    |
//|                                                                  |
//| Handles trading session boundaries (Asian, London, New York)     |
//| and institutional Kill Zones.                                    |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Phoenix Gold AI"
#property link      "https://www.google.com/"
#property version   "1.00"
#property once

#include "Utilities.mqh"
#include "Logger.mqh"

//+------------------------------------------------------------------+
//| Class CSessionFilter                                             |
//| Manages session checks and trading hour filters                  |
//+------------------------------------------------------------------+
class CSessionFilter
{
private:
   int            m_asia_start;
   int            m_asia_end;
   int            m_london_start;
   int            m_london_end;
   int            m_ny_start;
   int            m_ny_end;
   int            m_sydney_start;
   int            m_sydney_end;
   
   int            m_tokyo_kill_start;
   int            m_tokyo_kill_end;
   int            m_london_kill_start;
   int            m_london_kill_end;
   int            m_ny_kill_start;
   int            m_ny_kill_end;
    
   // GMT inputs storage
   string         m_asia_start_gmt;
   string         m_asia_end_gmt;
   string         m_london_start_gmt;
   string         m_london_end_gmt;
   string         m_ny_start_gmt;
   string         m_ny_end_gmt;
   string         m_sydney_start_gmt;
   string         m_sydney_end_gmt;
    
   // Killzone GMT strings
   string         m_tokyo_kill_start_gmt;
   string         m_tokyo_kill_end_gmt;
   string         m_london_kill_start_gmt;
   string         m_london_kill_end_gmt;
   string         m_ny_kill_start_gmt;
   string         m_ny_kill_end_gmt;
    
   int            m_gmt_offset_mins;
    
   void           UpdateGmtOffset();
   int            ConvertGmtToBroker(const string gmt_time_str);
   bool           IsTimeInRange(const int time_mins, const int start_mins, const int end_mins);

public:
                  CSessionFilter();
                 ~CSessionFilter() {}

    // Dynamic configuration methods
   void           SetSessions(const string asia_start, const string asia_end,
                              const string london_start, const string london_end,
                              const string ny_start, const string ny_end,
                              const string sydney_start, const string sydney_end);
                              
   void           SetKillZones(const string tokyo_start, const string tokyo_end,
                               const string london_start, const string london_end,
                               const string ny_start, const string ny_end);

   // Status check methods
   bool           IsAsianSessionActive(const datetime time);
   bool           IsLondonSessionActive(const datetime time);
   bool           IsNewYorkSessionActive(const datetime time);
   bool           IsSydneySessionActive(const datetime time);
   bool           IsAnySessionActive(const datetime time);
   bool           IsLondonNYOverlapActive(const datetime time);
   
   bool           IsTokyoKillZone(const datetime time);
   bool           IsLondonKillZone(const datetime time);
   bool           IsNewYorkKillZone(const datetime time);
   bool           IsAnyKillZoneActive(const datetime time);
};

//+------------------------------------------------------------------+
//| Constructor - Initializes default session times in GMT           |
//+------------------------------------------------------------------+
CSessionFilter::CSessionFilter() : m_gmt_offset_mins(120) // Default GMT+2
{
   // Default GMT times:
   // Asian: 22:00 GMT - 06:00 GMT (Tokyo/Asia)
   m_asia_start_gmt = "22:00";
   m_asia_end_gmt   = "06:00";
   
   // London: 08:00 GMT - 16:30 GMT
   m_london_start_gmt = "08:00";
   m_london_end_gmt   = "16:30";
   
   // New York: 13:30 GMT - 22:00 GMT
   m_ny_start_gmt = "13:30";
   m_ny_end_gmt   = "22:00";
   
   // Sydney: 22:00 GMT - 06:00 GMT
   m_sydney_start_gmt = "22:00";
   m_sydney_end_gmt   = "06:00";
   
   // Tokyo Open Kill Zone: 00:00 GMT - 02:00 GMT
   m_tokyo_kill_start_gmt = "00:00";
   m_tokyo_kill_end_gmt   = "02:00";
   
   // London Open Kill Zone: 07:00 GMT - 09:00 GMT
   m_london_kill_start_gmt = "07:00";
   m_london_kill_end_gmt   = "09:00";
   
   // NY Open Kill Zone: 12:30 GMT - 14:30 GMT
   m_ny_kill_start_gmt = "12:30";
   m_ny_kill_end_gmt   = "14:30";
}

//+------------------------------------------------------------------+
//| SetSessions                                                      |
//+------------------------------------------------------------------+
void CSessionFilter::SetSessions(const string asia_start, const string asia_end,
                                 const string london_start, const string london_end,
                                 const string ny_start, const string ny_end,
                                 const string sydney_start, const string sydney_end)
{
   m_asia_start_gmt = asia_start;
   m_asia_end_gmt = asia_end;
   m_london_start_gmt = london_start;
   m_london_end_gmt = london_end;
   m_ny_start_gmt = ny_start;
   m_ny_end_gmt = ny_end;
   m_sydney_start_gmt = sydney_start;
   m_sydney_end_gmt = sydney_end;
   
   Logger.Info(StringFormat("Sessions configured (GMT): Asia[%s-%s], London[%s-%s], NY[%s-%s], Sydney[%s-%s]", 
      asia_start, asia_end, london_start, london_end, ny_start, ny_end, sydney_start, sydney_end));
}

void CSessionFilter::SetKillZones(const string tokyo_start, const string tokyo_end,
                                  const string london_start, const string london_end,
                                  const string ny_start, const string ny_end)
{
   m_tokyo_kill_start_gmt = tokyo_start;
   m_tokyo_kill_end_gmt = tokyo_end;
   m_london_kill_start_gmt = london_start;
   m_london_kill_end_gmt = london_end;
   m_ny_kill_start_gmt = ny_start;
   m_ny_kill_end_gmt = ny_end;
   
   Logger.Info(StringFormat("Kill Zones configured (GMT): Tokyo[%s-%s], London[%s-%s], NY[%s-%s]", 
      tokyo_start, tokyo_end, london_start, london_end, ny_start, ny_end));
}

//+------------------------------------------------------------------+
//| IsTimeInRange                                                    |
//+------------------------------------------------------------------+
bool CSessionFilter::IsTimeInRange(const int time_mins, const int start_mins, const int end_mins)
{
   if(start_mins <= end_mins)
   {
      return (time_mins >= start_mins && time_mins <= end_mins);
   }
   // Midnight crossing case (e.g. 22:00 to 04:00)
   return (time_mins >= start_mins || time_mins <= end_mins);
}

//+------------------------------------------------------------------+
//| IsAsianSessionActive                                             |
//+------------------------------------------------------------------+
bool CSessionFilter::IsAsianSessionActive(const datetime time)
{
   if(CUtilities::IsWeekend(time)) return false;
   int start = ConvertGmtToBroker(m_asia_start_gmt);
   int end = ConvertGmtToBroker(m_asia_end_gmt);
   return IsTimeInRange(CUtilities::TimeToMinutes(time), start, end);
}

bool CSessionFilter::IsLondonSessionActive(const datetime time)
{
   if(CUtilities::IsWeekend(time)) return false;
   int start = ConvertGmtToBroker(m_london_start_gmt);
   int end = ConvertGmtToBroker(m_london_end_gmt);
   return IsTimeInRange(CUtilities::TimeToMinutes(time), start, end);
}

bool CSessionFilter::IsNewYorkSessionActive(const datetime time)
{
   if(CUtilities::IsWeekend(time)) return false;
   int start = ConvertGmtToBroker(m_ny_start_gmt);
   int end = ConvertGmtToBroker(m_ny_end_gmt);
   return IsTimeInRange(CUtilities::TimeToMinutes(time), start, end);
}

bool CSessionFilter::IsSydneySessionActive(const datetime time)
{
   if(CUtilities::IsWeekend(time)) return false;
   int start = ConvertGmtToBroker(m_sydney_start_gmt);
   int end = ConvertGmtToBroker(m_sydney_end_gmt);
   return IsTimeInRange(CUtilities::TimeToMinutes(time), start, end);
}

//+------------------------------------------------------------------+
//| IsAnySessionActive                                               |
//+------------------------------------------------------------------+
bool CSessionFilter::IsAnySessionActive(const datetime time)
{
   return (IsAsianSessionActive(time) || IsLondonSessionActive(time) || IsNewYorkSessionActive(time) || IsSydneySessionActive(time));
}

//+------------------------------------------------------------------+
//| IsLondonNYOverlapActive                                          |
//+------------------------------------------------------------------+
bool CSessionFilter::IsLondonNYOverlapActive(const datetime time)
{
   return (IsLondonSessionActive(time) && IsNewYorkSessionActive(time));
}

//+------------------------------------------------------------------+
//| IsTokyoKillZone                                                  |
//+------------------------------------------------------------------+
bool CSessionFilter::IsTokyoKillZone(const datetime time)
{
   if(CUtilities::IsWeekend(time)) return false;
   int start = ConvertGmtToBroker(m_tokyo_kill_start_gmt);
   int end = ConvertGmtToBroker(m_tokyo_kill_end_gmt);
   return IsTimeInRange(CUtilities::TimeToMinutes(time), start, end);
}

bool CSessionFilter::IsLondonKillZone(const datetime time)
{
   if(CUtilities::IsWeekend(time)) return false;
   int start = ConvertGmtToBroker(m_london_kill_start_gmt);
   int end = ConvertGmtToBroker(m_london_kill_end_gmt);
   return IsTimeInRange(CUtilities::TimeToMinutes(time), start, end);
}

bool CSessionFilter::IsNewYorkKillZone(const datetime time)
{
   if(CUtilities::IsWeekend(time)) return false;
   int start = ConvertGmtToBroker(m_ny_kill_start_gmt);
   int end = ConvertGmtToBroker(m_ny_kill_end_gmt);
   return IsTimeInRange(CUtilities::TimeToMinutes(time), start, end);
}

//+------------------------------------------------------------------+
//| IsAnyKillZoneActive                                              |
//+------------------------------------------------------------------+
bool CSessionFilter::IsAnyKillZoneActive(const datetime time)
{
   return (IsTokyoKillZone(time) || IsLondonKillZone(time) || IsNewYorkKillZone(time));
}

//+------------------------------------------------------------------+
//| UpdateGmtOffset                                                  |
//+------------------------------------------------------------------+
void CSessionFilter::UpdateGmtOffset()
{
   datetime now_broker = TimeCurrent();
   datetime now_gmt = TimeGMT();
   int diff_secs = (int)(now_broker - now_gmt);
   
   m_gmt_offset_mins = (int)MathRound((double)diff_secs / 60.0);
   
   static int last_offset = -999;
   if(m_gmt_offset_mins != last_offset)
   {
      Logger.Info(StringFormat("Broker GMT Offset updated dynamically: %+d minutes (%+.1f hours)", 
         m_gmt_offset_mins, (double)m_gmt_offset_mins / 60.0));
      last_offset = m_gmt_offset_mins;
   }
}

//+------------------------------------------------------------------+
//| ConvertGmtToBroker                                               |
//+------------------------------------------------------------------+
int CSessionFilter::ConvertGmtToBroker(const string gmt_time_str)
{
   int gmt_mins = CUtilities::StringToMinutes(gmt_time_str);
   if(gmt_mins == -1) return -1;
   
   UpdateGmtOffset();
   int broker_mins = (gmt_mins + m_gmt_offset_mins) % 1440;
   if(broker_mins < 0) broker_mins += 1440;
   return broker_mins;
}
