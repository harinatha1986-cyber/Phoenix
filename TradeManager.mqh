//+------------------------------------------------------------------+
//|                                                 TradeManager.mqh |
//|                                  Copyright 2026, Phoenix Gold AI |
//|                                       https://www.google.com/    |
//|                                                                  |
//| Coordinates trade execution, order modifications, trailing stops, |
//| break-even points, partial close logic, and broker constraints.  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Phoenix Gold AI"
#property link      "https://www.google.com/"
#property version   "1.00"
#property once

#include <Trade/Trade.mqh>
#include "Utilities.mqh"
#include "Logger.mqh"

//+------------------------------------------------------------------+
//| Class CTradeManager                                              |
//| Handles trade execution and active position modifications        |
//+------------------------------------------------------------------+
class CTradeManager
{
private:
   CTrade         m_trade;              // MQL5 standard trade execution class
   ulong          m_magic_number;       // Magic number for tracking EA orders
   int            m_slippage;           // Allowable slippage in points
   double         m_max_spread;         // Maximum allowable spread in points
   
   // Break Even configuration
   bool           m_use_break_even;
   double         m_be_activation;      // Points in profit before BE triggers
   double         m_be_offset;          // Points above entry for SL buffer
   
   // Trailing Stop configuration
   bool           m_use_trailing;
   double         m_trail_start;        // Points in profit before trailing starts
   double         m_trail_distance;     // SL distance behind price in points
   double         m_trail_step;         // Minimum SL movement step in points
   
   // ATR Trailing Stop configuration
   bool           m_use_atr_trailing;
   double         m_atr_trail_start_mult;
   double         m_atr_trail_dist_mult;
   double         m_atr_trail_step_mult;
   
   // Partial Close configuration (Roadmap)
   bool           m_use_partial;
   double         m_partial_pct1;
   double         m_target_rr1;
   double         m_partial_pct2;
   double         m_target_rr2;
   double         m_target_rr3;
   
   // Stealth Mode configuration
   bool           m_use_stealth;
   
   // Ticket state tracking
   struct TicketState
   {
      ulong  ticket;
      bool   tp1_hit;
      bool   tp2_hit;
      double virtual_sl;
      double virtual_tp;
   };
   
   TicketState    m_ticket_states[];
   int            m_ticket_states_count;
   
   // Roadmap time exits configuration
   bool           m_use_friday_exit;
   int            m_friday_exit_mins;
   bool           m_use_duration_exit;
   int            m_max_holding_mins;
   
   // Internal state helpers
   int            GetTicketStateIndex(const ulong ticket);
   void           AddTicketState(const ulong ticket, const double sl=0.0, const double tp=0.0);
   void           RemoveTicketState(const ulong ticket);
   void           SetupFillingMode(const string symbol);
   double         NormalizeVolume(const string symbol, const double volume);

public:
                  CTradeManager();
                 ~CTradeManager() {}
                 
   // Initialize managers
   void           Init(const ulong magic, const int slippage, const double max_spread);
   
   // Configure trade rules
   void           ConfigureBreakEven(const bool use_be, const double activation_pts, const double offset_pts);
   void           ConfigureTrailingStop(const bool use_trail, const double start_pts, const double dist_pts, const double step_pts);
   void           ConfigureAtrTrailing(const bool use_atr, const double start_mult, const double dist_mult, const double step_mult);
   void           ConfigurePartialClose3(const bool use_pc, const double pct1, const double rr1, const double pct2, const double rr2, const double rr3);
   void           ConfigureTimeExit(const bool use_friday, const string friday_time, const bool use_duration, const int max_holding_mins);
   void           ConfigureStealthMode(const bool use_stealth);
   void           CloseAllPositions(const string symbol);
   void           ProcessTimeExits(const string symbol);

   // Order Execution
   bool           OpenBuy(const double lot, const double sl, const double tp, const string comment="");
   bool           OpenSell(const double lot, const double sl, const double tp, const string comment="");
   
   // Position Management
   void           ManageActiveTrades(const string symbol, const double current_atr);
   
   // Helper Checks
   bool           IsPositionOpen(const string symbol);
   bool           CheckSpread(const string symbol, double &out_spread);
};

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CTradeManager::CTradeManager() : m_magic_number(991199),
                                 m_slippage(30),
                                 m_max_spread(25.0),
                                 m_use_break_even(true),
                                 m_be_activation(150.0),
                                 m_be_offset(20.0),
                                 m_use_trailing(true),
                                 m_trail_start(200.0),
                                 m_trail_distance(150.0),
                                 m_trail_step(20.0),
                                 m_use_atr_trailing(true),
                                 m_atr_trail_start_mult(2.0),
                                 m_atr_trail_dist_mult(1.5),
                                 m_atr_trail_step_mult(0.2),
                                 m_use_partial(true),
                                 m_partial_pct1(0.30),
                                 m_target_rr1(1.0),
                                 m_partial_pct2(0.30),
                                 m_target_rr2(2.0),
                                 m_target_rr3(3.0),
                                 m_use_stealth(true),
                                 m_ticket_states_count(0)
{
   ArrayResize(m_ticket_states, 0);
}

//+------------------------------------------------------------------+
//| Init                                                             |
//+------------------------------------------------------------------+
void CTradeManager::Init(const ulong magic, const int slippage, const double max_spread)
{
   m_magic_number = magic;
   m_slippage = slippage;
   m_max_spread = max_spread;
   
   m_trade.SetExpertMagicNumber(m_magic_number);
   m_trade.SetDeviationInPoints(m_slippage);
   
   Logger.Info(StringFormat("Trade Manager initialized. MagicNumber=%lld, Slippage=%d points, MaxSpread=%.1f points",
      m_magic_number, m_slippage, m_max_spread));
}

//+------------------------------------------------------------------+
//| ConfigureBreakEven                                               |
//+------------------------------------------------------------------+
void CTradeManager::ConfigureBreakEven(const bool use_be, const double activation_pts, const double offset_pts)
{
   m_use_break_even = use_be;
   m_be_activation = activation_pts;
   m_be_offset = offset_pts;
   
   Logger.Info(StringFormat("Break Even Configured: Enabled=%d, Activation=%.1f pts, Offset=%.1f pts",
      m_use_break_even, m_be_activation, m_be_offset));
}

//+------------------------------------------------------------------+
//| ConfigureTrailingStop                                            |
//+------------------------------------------------------------------+
void CTradeManager::ConfigureTrailingStop(const bool use_trail, const double start_pts, const double dist_pts, const double step_pts)
{
   m_use_trailing = use_trail;
   m_trail_start = start_pts;
   m_trail_distance = dist_pts;
   m_trail_step = step_pts;
   
   Logger.Info(StringFormat("Trailing Stop Configured: Enabled=%d, Start=%.1f pts, Distance=%.1f pts, Step=%.1f pts",
      m_use_trailing, m_trail_start, m_trail_distance, m_trail_step));
}

//+------------------------------------------------------------------+
//| ConfigureAtrTrailing                                             |
//+------------------------------------------------------------------+
void CTradeManager::ConfigureAtrTrailing(const bool use_atr, const double start_mult, const double dist_mult, const double step_mult)
{
   m_use_atr_trailing = use_atr;
   m_atr_trail_start_mult = start_mult;
   m_atr_trail_dist_mult = dist_mult;
   m_atr_trail_step_mult = step_mult;
   
   Logger.Info(StringFormat("ATR Trailing Configured: Enabled=%d, StartMult=%.2f, DistMult=%.2f, StepMult=%.2f",
      m_use_atr_trailing, m_atr_trail_start_mult, m_atr_trail_dist_mult, m_atr_trail_step_mult));
}

//+------------------------------------------------------------------+
//| ConfigurePartialClose3                                           |
//+------------------------------------------------------------------+
void CTradeManager::ConfigurePartialClose3(const bool use_pc, const double pct1, const double rr1, const double pct2, const double rr2, const double rr3)
{
   m_use_partial = use_pc;
   m_partial_pct1 = pct1;
   m_target_rr1 = rr1;
   m_partial_pct2 = pct2;
   m_target_rr2 = rr2;
   m_target_rr3 = rr3;
   
   Logger.Info(StringFormat("Partial Close 3-Stage Configured: Enabled=%d | TP1=%.2f%% at %.1f RR | TP2=%.2f%% at %.1f RR | TP3=Remaining at %.1f RR",
      m_use_partial, m_partial_pct1 * 100.0, m_target_rr1, m_partial_pct2 * 100.0, m_target_rr2, m_target_rr3));
}

//+------------------------------------------------------------------+
//| ConfigureStealthMode                                             |
//+------------------------------------------------------------------+
void CTradeManager::ConfigureStealthMode(const bool use_stealth)
{
   m_use_stealth = use_stealth;
   Logger.Info(StringFormat("Stealth Mode Configured: Enabled=%d", m_use_stealth));
}

//+------------------------------------------------------------------+
//| GetTicketStateIndex                                              |
//+------------------------------------------------------------------+
int CTradeManager::GetTicketStateIndex(const ulong ticket)
{
   for(int i = 0; i < m_ticket_states_count; i++)
   {
      if(m_ticket_states[i].ticket == ticket) return i;
   }
   return -1;
}

//+------------------------------------------------------------------+
//| AddTicketState                                                   |
//+------------------------------------------------------------------+
void CTradeManager::AddTicketState(const ulong ticket, const double sl, const double tp)
{
   int idx = GetTicketStateIndex(ticket);
   if(idx != -1)
   {
      if(sl > 0.0) m_ticket_states[idx].virtual_sl = sl;
      if(tp > 0.0) m_ticket_states[idx].virtual_tp = tp;
      return;
   }
   
   m_ticket_states_count++;
   ArrayResize(m_ticket_states, m_ticket_states_count);
   int new_idx = m_ticket_states_count - 1;
   m_ticket_states[new_idx].ticket = ticket;
   m_ticket_states[new_idx].tp1_hit = false;
   m_ticket_states[new_idx].tp2_hit = false;
   m_ticket_states[new_idx].virtual_sl = sl;
   m_ticket_states[new_idx].virtual_tp = tp;
}

//+------------------------------------------------------------------+
//| RemoveTicketState                                                |
//+------------------------------------------------------------------+
void CTradeManager::RemoveTicketState(const ulong ticket)
{
   int idx = GetTicketStateIndex(ticket);
   if(idx == -1) return;
   
   for(int i = idx; i < m_ticket_states_count - 1; i++)
   {
      m_ticket_states[i] = m_ticket_states[i + 1];
   }
   m_ticket_states_count--;
   ArrayResize(m_ticket_states, m_ticket_states_count);
}

//+------------------------------------------------------------------+
//| SetupFillingMode                                                 |
//+------------------------------------------------------------------+
void CTradeManager::SetupFillingMode(const string symbol)
{
   uint filling = (uint)SymbolInfoInteger(symbol, SYMBOL_FILLING_MODE);
   if((filling & SYMBOL_FILLING_FOK) != 0)
   {
      m_trade.SetTypeFilling(ORDER_FILLING_FOK);
   }
   else if((filling & SYMBOL_FILLING_IOC) != 0)
   {
      m_trade.SetTypeFilling(ORDER_FILLING_IOC);
   }
   else
   {
      m_trade.SetTypeFilling(ORDER_FILLING_RETURN);
   }
}

//+------------------------------------------------------------------+
//| NormalizeVolume                                                  |
//+------------------------------------------------------------------+
double CTradeManager::NormalizeVolume(const string symbol, const double volume)
{
   double min_lot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   double max_lot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   
   double normalized = MathFloor(volume / step) * step;
   if(normalized < min_lot) normalized = min_lot;
   if(normalized > max_lot) normalized = max_lot;
   
   int decimals = 0;
   double s = step;
   while(s < 1.0) { s *= 10.0; decimals++; }
   
   return NormalizeDouble(normalized, decimals);
}



//+------------------------------------------------------------------+
//| IsPositionOpen                                                   |
//+------------------------------------------------------------------+
bool CTradeManager::IsPositionOpen(const string symbol)
{
   int total = PositionsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0)
      {
         if(PositionGetString(POSITION_SYMBOL) == symbol && 
            PositionGetInteger(POSITION_MAGIC) == m_magic_number)
         {
            return true;
         }
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| CheckSpread                                                      |
//+------------------------------------------------------------------+
bool CTradeManager::CheckSpread(const string symbol, double &out_spread)
{
   double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   
   if(point <= 0.0) return false;
   
   out_spread = (ask - bid) / point;
   return (out_spread <= m_max_spread);
}

//+------------------------------------------------------------------+
//| OpenBuy                                                          |
//+------------------------------------------------------------------+
bool CTradeManager::OpenBuy(const double lot, const double sl, const double tp, const string comment="")
{
   string symbol = Symbol();
   if(IsPositionOpen(symbol))
   {
      Logger.Warning("Order Buy Blocked: Position already exists on this symbol.");
      return false;
   }
   
   double spread = 0.0;
   if(!CheckSpread(symbol, spread))
   {
      Logger.Warning(StringFormat("Order Buy Blocked: Spread (%.1f points) exceeds max threshold (%.1f points)", spread, m_max_spread));
      return false;
   }
   
   SetupFillingMode(symbol);
   double price = SymbolInfoDouble(symbol, SYMBOL_ASK);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   
   // Normalize price inputs
   double norm_sl = CUtilities::NormalizePrice(symbol, sl);
   double norm_tp = CUtilities::NormalizePrice(symbol, tp);
   
   double send_sl = norm_sl;
   double send_tp = norm_tp;
   
   if(m_use_stealth)
   {
      send_sl = CUtilities::NormalizePrice(symbol, price - (1000.0 * point)); // Emergency backup SL
      send_tp = 0.0; // No physical TP
   }
   
   if(m_trade.Buy(lot, symbol, price, send_sl, send_tp, comment))
   {
      ulong ticket = m_trade.ResultOrder();
      AddTicketState(ticket, sl, tp);
      
      Logger.Trade(StringFormat("BUY Execution Success: Ticket %lld | Price %.2f | Lot %.2f | SL %.2f (Send: %.2f) | TP %.2f (Send: %.2f) | Stealth=%d",
         (long)ticket, price, lot, sl, send_sl, tp, send_tp, m_use_stealth));
      return true;
   }
   
   Logger.Error(StringFormat("BUY Execution Failed: Error %d (%s)", m_trade.ResultRetcode(), m_trade.ResultRetcodeDescription()));
   return false;
}

//+------------------------------------------------------------------+
//| OpenSell                                                         |
//+------------------------------------------------------------------+
bool CTradeManager::OpenSell(const double lot, const double sl, const double tp, const string comment="")
{
   string symbol = Symbol();
   if(IsPositionOpen(symbol))
   {
      Logger.Warning("Order Sell Blocked: Position already exists on this symbol.");
      return false;
   }
   
   double spread = 0.0;
   if(!CheckSpread(symbol, spread))
   {
      Logger.Warning(StringFormat("Order Sell Blocked: Spread (%.1f points) exceeds max threshold (%.1f points)", spread, m_max_spread));
      return false;
   }
   
   SetupFillingMode(symbol);
   double price = SymbolInfoDouble(symbol, SYMBOL_BID);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   
   // Normalize price inputs
   double norm_sl = CUtilities::NormalizePrice(symbol, sl);
   double norm_tp = CUtilities::NormalizePrice(symbol, tp);
   
   double send_sl = norm_sl;
   double send_tp = norm_tp;
   
   if(m_use_stealth)
   {
      send_sl = CUtilities::NormalizePrice(symbol, price + (1000.0 * point)); // Emergency backup SL
      send_tp = 0.0; // No physical TP
   }
   
   if(m_trade.Sell(lot, symbol, price, send_sl, send_tp, comment))
   {
      ulong ticket = m_trade.ResultOrder();
      AddTicketState(ticket, sl, tp);
      
      Logger.Trade(StringFormat("SELL Execution Success: Ticket %lld | Price %.2f | Lot %.2f | SL %.2f (Send: %.2f) | TP %.2f (Send: %.2f) | Stealth=%d",
         (long)ticket, price, lot, sl, send_sl, tp, send_tp, m_use_stealth));
      return true;
   }
   
   Logger.Error(StringFormat("SELL Execution Failed: Error %d (%s)", m_trade.ResultRetcode(), m_trade.ResultRetcodeDescription()));
   return false;
}

//+------------------------------------------------------------------+
//| ManageActiveTrades                                               |
//+------------------------------------------------------------------+
void CTradeManager::ManageActiveTrades(const string symbol, const double current_atr)
{
   // Process roadmap time exits first
   ProcessTimeExits(symbol);
   
   // Cleanup inactive ticket states
   for(int j = m_ticket_states_count - 1; j >= 0; j--)
   {
      ulong tk = m_ticket_states[j].ticket;
      bool still_open = false;
      int pos_tot = PositionsTotal();
      for(int p = 0; p < pos_tot; p++)
      {
         ulong cur_tk = PositionGetTicket(p);
         if(cur_tk == tk)
         {
            still_open = true;
            break;
         }
      }
      if(!still_open)
      {
         RemoveTicketState(tk);
      }
   }
   
   int total = PositionsTotal();
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
   
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      
      if(PositionGetString(POSITION_SYMBOL) != symbol || PositionGetInteger(POSITION_MAGIC) != m_magic_number)
      {
         continue;
      }
      
      long type = PositionGetInteger(POSITION_TYPE);
      double entry_price = PositionGetDouble(POSITION_PRICE_OPEN);
      double current_sl = PositionGetDouble(POSITION_SL);
      double current_tp = PositionGetDouble(POSITION_TP);
      double volume = PositionGetDouble(POSITION_VOLUME);
      
      // Add and retrieve ticket state
      AddTicketState(ticket);
      int idx = GetTicketStateIndex(ticket);
      if(idx == -1) continue;
      
      // Virtualize parameters if Stealth Mode is enabled
      double effective_sl = current_sl;
      double effective_tp = current_tp;
      if(m_use_stealth)
      {
         if(m_ticket_states[idx].virtual_sl > 0.0) effective_sl = m_ticket_states[idx].virtual_sl;
         if(m_ticket_states[idx].virtual_tp > 0.0) effective_tp = m_ticket_states[idx].virtual_tp;
      }
      
      // Check Stealth Mode exit thresholds first
      if(m_use_stealth)
      {
         bool trigger_stealth_exit = false;
         string exit_reason = "";
         
         if(type == POSITION_TYPE_BUY)
         {
            if(bid <= effective_sl)
            {
               trigger_stealth_exit = true;
               exit_reason = StringFormat("Stealth SL Hit (Bid: %.2f <= SL: %.2f)", bid, effective_sl);
            }
            else if(effective_tp > 0.0 && bid >= effective_tp)
            {
               trigger_stealth_exit = true;
               exit_reason = StringFormat("Stealth TP Hit (Bid: %.2f >= TP: %.2f)", bid, effective_tp);
            }
         }
         else if(type == POSITION_TYPE_SELL)
         {
            if(ask >= effective_sl)
            {
               trigger_stealth_exit = true;
               exit_reason = StringFormat("Stealth SL Hit (Ask: %.2f >= SL: %.2f)", ask, effective_sl);
            }
            else if(effective_tp > 0.0 && ask <= effective_tp)
            {
               trigger_stealth_exit = true;
               exit_reason = StringFormat("Stealth TP Hit (Ask: %.2f <= TP: %.2f)", ask, effective_tp);
            }
         }
         
         if(trigger_stealth_exit)
         {
            Logger.Trade(StringFormat("Executing Stealth Market Exit for Ticket %lld: %s", (long)ticket, exit_reason));
            SetupFillingMode(symbol);
            if(m_trade.PositionClose(ticket, m_slippage))
            {
               RemoveTicketState(ticket);
               continue;
            }
            else
            {
               Logger.Error(StringFormat("Stealth Exit Execution Failed for Ticket %lld", (long)ticket));
            }
         }
      }
      
      // Calculate current trade parameters based on effective SL
      double risk_pts = 0.0;
      if(type == POSITION_TYPE_BUY)
      {
         risk_pts = (entry_price - effective_sl) / point;
      }
      else
      {
         risk_pts = (effective_sl - entry_price) / point;
      }
      
      if(risk_pts <= 0.0) risk_pts = 100.0; // Fallback
      
      double current_profit_pts = 0.0;
      if(type == POSITION_TYPE_BUY)
      {
         current_profit_pts = (bid - entry_price) / point;
      }
      else
      {
         current_profit_pts = (entry_price - ask) / point;
      }
      
      // 1. Roadmap 3-Stage Take Profits (Partial Close)
      if(m_use_partial)
      {
         // Stage 1 (TP1): Close 30%, move SL to Break Even
         if(!m_ticket_states[idx].tp1_hit)
         {
            if(current_profit_pts >= risk_pts * m_target_rr1)
            {
               double close_vol = NormalizeVolume(symbol, volume * m_partial_pct1);
               if(close_vol > 0.0 && close_vol < volume)
               {
                  Logger.Info(StringFormat("TP1 Hit: Executing Partial Close %lld | Vol %.2f", (long)ticket, close_vol));
                  SetupFillingMode(symbol);
                  if(m_trade.PositionClosePartial(ticket, close_vol, m_slippage))
                  {
                     m_ticket_states[idx].tp1_hit = true;
                     
                     // Move SL to Break Even
                     double new_sl = (type == POSITION_TYPE_BUY) ? entry_price + (m_be_offset * point) : entry_price - (m_be_offset * point);
                     new_sl = CUtilities::NormalizePrice(symbol, new_sl);
                     
                     if(m_use_stealth)
                     {
                        m_ticket_states[idx].virtual_sl = new_sl;
                        Logger.Info(StringFormat("Stealth SL updated to BE: Ticket %lld | SL: %.2f", (long)ticket, new_sl));
                     }
                     else
                     {
                        m_trade.PositionModify(ticket, new_sl, effective_tp);
                     }
                     
                     Logger.Trade(StringFormat("TP1 Success: Ticket %lld | Closed %.2f | SL moved to BE", (long)ticket, close_vol));
                     continue; // Re-evaluate on next pass
                  }
               }
            }
         }
         // Stage 2 (TP2): Close 30%
         else if(!m_ticket_states[idx].tp2_hit)
         {
            if(current_profit_pts >= risk_pts * m_target_rr2)
            {
               double close_vol = NormalizeVolume(symbol, volume * m_partial_pct2);
               if(close_vol > 0.0 && close_vol < volume)
               {
                  Logger.Info(StringFormat("TP2 Hit: Executing Partial Close %lld | Vol %.2f", (long)ticket, close_vol));
                  SetupFillingMode(symbol);
                  if(m_trade.PositionClosePartial(ticket, close_vol, m_slippage))
                  {
                     m_ticket_states[idx].tp2_hit = true;
                     Logger.Trade(StringFormat("TP2 Success: Ticket %lld | Closed %.2f", (long)ticket, close_vol));
                     continue;
                  }
               }
            }
         }
         // Stage 3 (TP3): Close Remaining position
         else
         {
            if(current_profit_pts >= risk_pts * m_target_rr3)
            {
               Logger.Info(StringFormat("TP3 Hit: Closing remaining position %lld | Vol %.2f", (long)ticket, volume));
               SetupFillingMode(symbol);
               if(m_trade.PositionClose(ticket, m_slippage))
               {
                  Logger.Trade(StringFormat("TP3 Success: Ticket %lld fully closed", (long)ticket));
                  RemoveTicketState(ticket);
                  continue;
               }
            }
         }
      }
      
      // 2. Break Even logic (Standard fallback if 3-stage partials is disabled but BE is on)
      if(m_use_break_even && !m_use_partial)
      {
         bool trigger_be = false;
         double new_sl = 0.0;
         
         if(type == POSITION_TYPE_BUY)
         {
            if((bid - entry_price) >= m_be_activation * point && effective_sl < entry_price)
            {
               new_sl = entry_price + (m_be_offset * point);
               trigger_be = true;
            }
         }
         else if(type == POSITION_TYPE_SELL)
         {
            if((entry_price - ask) >= m_be_activation * point && (effective_sl > entry_price || effective_sl == 0.0))
            {
               new_sl = entry_price - (m_be_offset * point);
               trigger_be = true;
            }
         }
         
         if(trigger_be)
         {
            new_sl = CUtilities::NormalizePrice(symbol, new_sl);
            
            if(m_use_stealth)
            {
               m_ticket_states[idx].virtual_sl = new_sl;
               Logger.Info(StringFormat("Stealth SL modified to BE: Ticket %lld | SL %.2f -> %.2f", (long)ticket, effective_sl, new_sl));
            }
            else
            {
               Logger.Info(StringFormat("Modifying SL to Break Even: Ticket %lld | SL %.2f -> %.2f", (long)ticket, effective_sl, new_sl));
               if(!m_trade.PositionModify(ticket, new_sl, effective_tp))
               {
                  Logger.Error(StringFormat("Break Even Modification Failed: Ticket %lld", (long)ticket));
               }
            }
            continue;
         }
      }
      
      // 3. Trailing Stop logic (Atr / Fixed points)
      if(m_use_trailing)
      {
         bool trigger_trail = false;
         double new_sl = 0.0;
         
         double t_start = m_trail_start;
         double t_distance = m_trail_distance;
         double t_step = m_trail_step;
         
         if(m_use_atr_trailing && current_atr > 0.0)
         {
            t_start    = (current_atr * m_atr_trail_start_mult) / point;
            t_distance = (current_atr * m_atr_trail_dist_mult) / point;
            t_step     = (current_atr * m_atr_trail_step_mult) / point;
         }
         
         if(type == POSITION_TYPE_BUY)
         {
            if((bid - entry_price) >= t_start * point)
            {
               double prospective_sl = bid - (t_distance * point);
               // Only move trailing stop UP (never down)
               if(prospective_sl > effective_sl + (t_step * point) || effective_sl == 0.0)
               {
                  new_sl = prospective_sl;
                  trigger_trail = true;
               }
            }
         }
         else if(type == POSITION_TYPE_SELL)
         {
            if((entry_price - ask) >= t_start * point)
            {
               double prospective_sl = ask + (t_distance * point);
               // Only move trailing stop DOWN (never up)
               if(prospective_sl < effective_sl - (t_step * point) || effective_sl == 0.0)
               {
                  new_sl = prospective_sl;
                  trigger_trail = true;
               }
            }
         }
         
         if(trigger_trail)
         {
            new_sl = CUtilities::NormalizePrice(symbol, new_sl);
            
            if(m_use_stealth)
            {
               m_ticket_states[idx].virtual_sl = new_sl;
               Logger.Info(StringFormat("Stealth SL modified by Trail: Ticket %lld | SL %.2f -> %.2f", (long)ticket, effective_sl, new_sl));
            }
            else
            {
               Logger.Info(StringFormat("Modifying SL via Trailing Stop: Ticket %lld | SL %.2f -> %.2f", (long)ticket, effective_sl, new_sl));
               if(!m_trade.PositionModify(ticket, new_sl, effective_tp))
               {
                  Logger.Error(StringFormat("Trailing Modification Failed: Ticket %lld", (long)ticket));
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| ConfigureTimeExit                                                |
//+------------------------------------------------------------------+
void CTradeManager::ConfigureTimeExit(const bool use_friday, const string friday_time, const bool use_duration, const int max_holding_mins)
{
   m_use_friday_exit = use_friday;
   m_friday_exit_mins = CUtilities::StringToMinutes(friday_time);
   m_use_duration_exit = use_duration;
   m_max_holding_mins = max_holding_mins;
   
   if(m_friday_exit_mins == -1) m_friday_exit_mins = 1320; // 22:00 fallback
   
   Logger.Info(StringFormat("Time Exit Configured: FridayExit=%d at %s (%d mins), MaxDurationExit=%d (%d mins)",
      m_use_friday_exit, friday_time, m_friday_exit_mins, m_use_duration_exit, m_max_holding_mins));
}

//+------------------------------------------------------------------+
//| CloseAllPositions                                                |
//+------------------------------------------------------------------+
void CTradeManager::CloseAllPositions(const string symbol)
{
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0)
      {
         if(PositionGetString(POSITION_SYMBOL) == symbol && 
            PositionGetInteger(POSITION_MAGIC) == m_magic_number)
         {
            Logger.Warning(StringFormat("EMERGENCY EXIT: Closing position ticket %lld", (long)ticket));
            SetupFillingMode(symbol);
            if(m_trade.PositionClose(ticket, m_slippage))
            {
               Logger.Trade(StringFormat("Emergency Close Success: Ticket %lld", (long)ticket));
            }
            else
            {
               Logger.Error(StringFormat("Emergency Close Failed: Ticket %lld. Error code: %d", (long)ticket, m_trade.ResultRetcode()));
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| ProcessTimeExits                                                 |
//+------------------------------------------------------------------+
void CTradeManager::ProcessTimeExits(const string symbol)
{
   datetime now = TimeCurrent();
   MqlDateTime dt;
   TimeToStruct(now, dt);
   
   // 1. Friday Exit
   if(m_use_friday_exit && dt.day_of_week == 5) // Friday
   {
      int current_mins = (dt.hour * 60) + dt.min;
      if(current_mins >= m_friday_exit_mins)
      {
         Logger.Info("Friday time exit trigger. Closing all active positions.");
         CloseAllPositions(symbol);
         return;
      }
   }
   
   // 2. Maximum Holding Duration Exit
   if(m_use_duration_exit && m_max_holding_mins > 0)
   {
      int total = PositionsTotal();
      for(int i = total - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket > 0)
         {
            if(PositionGetString(POSITION_SYMBOL) == symbol && 
               PositionGetInteger(POSITION_MAGIC) == m_magic_number)
            {
               datetime open_time = (datetime)PositionGetInteger(POSITION_TIME);
               long elapsed_sec = (long)now - (long)open_time;
               if(elapsed_sec >= m_max_holding_mins * 60)
                 {
                    Logger.Info(StringFormat("Trade Duration Exit: Position ticket %lld exceeded max holding time (%d mins)", (long)ticket, m_max_holding_mins));
                    SetupFillingMode(symbol);
                    if(m_trade.PositionClose(ticket, m_slippage))
                    {
                       Logger.Trade(StringFormat("Duration Close Success: Ticket %lld", (long)ticket));
                    }
                 }
            }
         }
      }
   }
}
