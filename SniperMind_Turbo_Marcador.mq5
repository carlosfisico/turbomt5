//+------------------------------------------------------------------+
//|  SniperMind_Turbo_Marcador.mq5                                   |
//|  Simula SniperMind Turbo sobre el ultimo dia sin enviar ordenes  |
//|  Dibuja entradas y salidas detectadas en el grafico M1           |
//+------------------------------------------------------------------+
#property strict

enum ExecutionMode
{
   MODE_MARK_ONLY = 0,
   MODE_AUTO_TRADE = 1
};

enum DirectionMode
{
   DIR_BOTH = 0,
   DIR_LONG_ONLY = 1,
   DIR_SHORT_ONLY = 2
};

input string GoldSymbol           = "";
input ExecutionMode ModoEjecucion = MODE_MARK_ONLY;
input DirectionMode DireccionPermitida = DIR_BOTH;
input double LotSize              = 0.01;
input int    MagicNumber          = 77778;
input int    ATR_Period           = 14;
input int    ATR_SMA_Period       = 50;
input double Regimen_Turbo        = 1.5;
input double Regimen_Siesta       = 0.8;
input double Threshold_Turbo      = 2.5;
input double Trail_Turbo          = 35.0;
input double Threshold_Normal     = 3.0;
input double Trail_Normal         = 30.0;
input double Threshold_Siesta     = 3.5;
input double Trail_Siesta         = 25.0;
input double Trail_Momentum       = 40.0;
input int    MomentumBars         = 3;
input int    MinHoldBars          = 5;
input double StopLoss_Points      = 100.0;
input int    CooldownMinutes      = 15;
input bool   CierreViernes        = true;
input int    MaxConsecSameDir     = 2;
input int    LookbackHours        = 24;
input bool   LimpiarMarcasPrevias = true;
input string ReportFileName       = "SniperMind_Turbo_signals_lastday.csv";
input int    ServerToLocalOffsetHours = -8;
input int    FocusBarsBeforeTrade = 5;
input int    FocusBarsAfterTrade  = 5;

struct SimTrade
{
   bool     active;
   bool     isBuy;
   datetime entryTime;
   double   entryPrice;
   double   exitPrice;
   datetime exitTime;
   double   trailPeak;
   bool     trailActive;
   bool     momentumActive;
   int      barsInTrade;
   string   direction;
   string   exitReason;
   string   regime;
   double   regimeRatio;
   double   thresholdAtEntry;
   double   trailPctBase;
   double   bodyAtrRatio;
   double   atrAtEntry;
};

string   g_prefix = "SMT_MARK_";
datetime g_lastProcessedBar = 0;
string   g_symbol = "";
datetime g_ultimoTradeTimeLive = 0;
int      g_barsEnTradeLive = 0;
double   g_trailPicoLive = 0;
bool     g_trailActivoLive = false;
string   g_ultimaDireccionLive = "";
int      g_consecSameDirLive = 0;
datetime g_lastSignalBarTimeLive = 0;
datetime g_lastTrailBarTimeLive = 0;
string   g_regimenActualLive = "NORMAL";
double   g_regimenRatioLive = 1.0;
double   g_thresholdActivoLive = 3.0;
double   g_trailPctActivoLive = 30.0;
bool     g_momentumActivoLive = false;
SimTrade  g_tradeList[];
int       g_currentTradeIndex = -1;
string    g_headerText = "";
string    g_summaryText = "";
bool      g_showSummaryText = true;

int OnInit()
{
   g_symbol = (StringLen(GoldSymbol) > 0) ? GoldSymbol : _Symbol;

   if(_Period != PERIOD_M1)
      Print("SM Turbo marcador: recomendado usar grafico M1.");

   Print("SM Turbo marcador: simbolo activo=", g_symbol, " timeframe=", EnumToString((ENUM_TIMEFRAMES)_Period));
   ProcesarUltimoDia();
   return(INIT_SUCCEEDED);
}

void OnTick()
{
   if(ModoEjecucion == MODE_AUTO_TRADE)
      GestionarModoOperativo();

   MqlRates rate[];
   ArraySetAsSeries(rate, true);
   if(CopyRates(g_symbol, PERIOD_M1, 0, 1, rate) < 1)
      return;

   if(rate[0].time == g_lastProcessedBar)
      return;

   ProcesarUltimoDia();
}

void ProcesarUltimoDia()
{
   MqlRates latest[];
   ArraySetAsSeries(latest, true);
   if(CopyRates(g_symbol, PERIOD_M1, 0, 1, latest) < 1) {
      Print("SM Turbo marcador: no se pudo leer la ultima vela de ", g_symbol);
      return;
   }
   g_lastProcessedBar = latest[0].time;

   if(LimpiarMarcasPrevias)
      LimpiarObjetos();

   datetime endTime = TimeCurrent();
   datetime startTime = endTime - LookbackHours * 3600;

   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int copiedRates = CopyRates(g_symbol, PERIOD_M1, startTime - (ATR_SMA_Period + ATR_Period + 10) * 60, endTime, rates);
   if(copiedRates <= ATR_SMA_Period + ATR_Period + 5) {
      Comment("SM Turbo: sin suficientes velas M1 para ", g_symbol);
      Print("SM Turbo marcador: no hubo suficientes velas M1.");
      return;
   }

   int hATR = iATR(g_symbol, PERIOD_M1, ATR_Period);
   if(hATR == INVALID_HANDLE) {
      Comment("SM Turbo: no se pudo crear ATR para ", g_symbol);
      Print("SM Turbo marcador: no se pudo crear ATR. Error ", GetLastError());
      return;
   }

   double atrBuf[];
   ArraySetAsSeries(atrBuf, false);
   int copiedATR = CopyBuffer(hATR, 0, 0, copiedRates, atrBuf);
   IndicatorRelease(hATR);
   if(copiedATR != copiedRates) {
      Comment("SM Turbo: ATR incompleto para ", g_symbol);
      Print("SM Turbo marcador: ATR incompleto. Velas=", copiedRates, " ATR=", copiedATR);
      return;
   }

   SimTrade trade;
   ResetTrade(trade);

   datetime ultimoTradeTime = 0;
   string ultimaDireccion = "";
   int consecSameDir = 0;
   int totalTrades = 0;
   int totalWins = 0;
   double totalPoints = 0;
   string report = "index,direction,entry_time,entry_price,exit_time,exit_price,points,pnl_money,reason,regime,regime_ratio,threshold,trail_base,momentum,body_atr_ratio,atr_entry\n";
   string summary = "";
   ArrayResize(g_tradeList, 0);

   for(int i = ATR_SMA_Period; i < copiedRates - 1; i++) {
      datetime barTime = rates[i].time;
      if(barTime < startTime)
         continue;

      if(CierreViernes) {
         MqlDateTime dt;
         TimeToStruct(barTime, dt);
         if(dt.day_of_week == 5 && dt.hour >= 20) {
            if(trade.active) {
               CerrarTrade(trade, rates[i].open, barTime, "CIERRE VIERNES");
               RegistrarTradeCerrado(trade, totalTrades, totalWins, totalPoints, report, summary);
            }
            continue;
         }
      }

      if(trade.active) {
         GestionarTradeSimulado(trade, rates, i);
         if(!trade.active)
            RegistrarTradeCerrado(trade, totalTrades, totalWins, totalPoints, report, summary);
         continue;
      }

      if(ultimoTradeTime > 0 && (barTime - ultimoTradeTime) < CooldownMinutes * 60)
         continue;

      if(atrBuf[i] <= 0)
         continue;

      double atrSMA = CalcularATRSMA(atrBuf, i, ATR_SMA_Period);
      if(atrSMA <= 0)
         continue;

      string regime = "";
      double regimeRatio = 0;
      double thresholdActivo = 0;
      double trailBase = 0;
      DeterminarRegimen(atrBuf[i], atrSMA, regime, regimeRatio, thresholdActivo, trailBase);

      double body = MathAbs(rates[i].close - rates[i].open);
      double ratio = body / atrBuf[i];
      if(ratio < thresholdActivo)
         continue;

      string direccion = (rates[i].close > rates[i].open) ? "BUY" : "SELL";
      if(direccion == ultimaDireccion) {
         consecSameDir++;
         if(consecSameDir >= MaxConsecSameDir)
            continue;
      } else {
         consecSameDir = 0;
      }

      trade.active          = true;
      trade.isBuy           = (direccion == "BUY");
      trade.entryTime       = rates[i + 1].time;
      trade.entryPrice      = rates[i + 1].open;
      trade.direction       = direccion;
      trade.bodyAtrRatio    = ratio;
      trade.atrAtEntry      = atrBuf[i];
      trade.regime          = regime;
      trade.regimeRatio     = regimeRatio;
      trade.thresholdAtEntry = thresholdActivo;
      trade.trailPctBase    = trailBase;
      trade.trailPeak       = 0;
      trade.trailActive     = false;
      trade.momentumActive  = false;
      trade.barsInTrade     = 0;
      trade.exitPrice       = 0;
      trade.exitTime        = 0;
      trade.exitReason      = "";

      ultimaDireccion = direccion;
      ultimoTradeTime = trade.entryTime;
   }

   if(trade.active) {
      CerrarTrade(trade, rates[copiedRates - 1].close, rates[copiedRates - 1].time, "FIN DE VENTANA");
      RegistrarTradeCerrado(trade, totalTrades, totalWins, totalPoints, report, summary);
   }

   GuardarReporte(report);

   string header = "SM Turbo " + g_symbol
                 + " | modo=" + TextoModoEjecucion()
                 + " | dir=" + TextoDireccionPermitida()
                 + " | trades=" + IntegerToString(totalTrades)
                 + " wins=" + IntegerToString(totalWins)
                 + " puntos=" + DoubleToString(totalPoints, 2)
                 + " | lookback=" + IntegerToString(LookbackHours) + "h";
   g_headerText = header;
   g_summaryText = summary;
   if(totalTrades <= 0)
      g_currentTradeIndex = -1;
   else if(g_currentTradeIndex < 0 || g_currentTradeIndex >= totalTrades)
      g_currentTradeIndex = 0;

   ActualizarTextoPantalla();

   DibujarGuiasHorarias(startTime, endTime);
   CrearBotonesNavegacion();
   Print("SM Turbo marcador resumen: trades=", totalTrades, " wins=", totalWins, " puntos=", DoubleToString(totalPoints, 2));
   ChartRedraw(0);
}

void GestionarModoOperativo()
{
   ActualizarRegimenLive();

   if(CierreViernes) {
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      if(dt.day_of_week == 5 && dt.hour >= 20) {
         CerrarTodasLasOperacionesLive("CIERRE VIERNES");
         return;
      }
   }

   if(HayOperacionBotLive()) {
      GestionarTrailingLive();
   } else {
      BuscarEntradaLive();
   }
}

void ActualizarRegimenLive()
{
   int hATR = iATR(g_symbol, PERIOD_M1, ATR_Period);
   if(hATR == INVALID_HANDLE) return;

   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(hATR, 0, 1, 1, atrBuf) <= 0) {
      IndicatorRelease(hATR);
      return;
   }
   double atrActual = atrBuf[0];

   double atrHistory[];
   ArraySetAsSeries(atrHistory, true);
   if(CopyBuffer(hATR, 0, 1, ATR_SMA_Period, atrHistory) < ATR_SMA_Period) {
      IndicatorRelease(hATR);
      return;
   }
   IndicatorRelease(hATR);

   double suma = 0;
   for(int i = 0; i < ATR_SMA_Period; i++)
      suma += atrHistory[i];

   double atrSMA = suma / ATR_SMA_Period;
   if(atrSMA <= 0)
      return;

   DeterminarRegimen(atrActual, atrSMA, g_regimenActualLive, g_regimenRatioLive, g_thresholdActivoLive, g_trailPctActivoLive);
}

bool DetectarSniperSignalLive(string &direccion, double &ratio, double &atrVal)
{
   int hATR = iATR(g_symbol, PERIOD_M1, ATR_Period);
   if(hATR == INVALID_HANDLE) return false;

   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(hATR, 0, 1, 1, atrBuf) <= 0) {
      IndicatorRelease(hATR);
      return false;
   }
   atrVal = atrBuf[0];
   IndicatorRelease(hATR);
   if(atrVal <= 0) return false;

   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   if(CopyRates(g_symbol, PERIOD_M1, 1, 1, rates) < 1) return false;
   if(rates[0].time <= g_lastSignalBarTimeLive) return false;

   double body = MathAbs(rates[0].close - rates[0].open);
   ratio = body / atrVal;
   if(ratio < g_thresholdActivoLive) return false;

   direccion = (rates[0].close > rates[0].open) ? "BUY" : "SELL";
   g_lastSignalBarTimeLive = rates[0].time;
   return true;
}

bool DireccionPermitidaLive(string direccion)
{
   if(DireccionPermitida == DIR_BOTH) return true;
   if(DireccionPermitida == DIR_LONG_ONLY) return (direccion == "BUY");
   if(DireccionPermitida == DIR_SHORT_ONLY) return (direccion == "SELL");
   return true;
}

void BuscarEntradaLive()
{
   datetime now = TimeCurrent();
   if(now - g_ultimoTradeTimeLive < CooldownMinutes * 60) return;

   string direccion = "";
   double ratio = 0;
   double atrVal = 0;
   if(!DetectarSniperSignalLive(direccion, ratio, atrVal)) return;
   if(!DireccionPermitidaLive(direccion)) return;

   if(direccion == g_ultimaDireccionLive) {
      g_consecSameDirLive++;
      if(g_consecSameDirLive >= MaxConsecSameDir)
         return;
   } else {
      g_consecSameDirLive = 0;
   }

   bool esBuy = (direccion == "BUY");
   double precio = SymbolInfoDouble(g_symbol, esBuy ? SYMBOL_ASK : SYMBOL_BID);
   double slBroker = esBuy ? precio - StopLoss_Points : precio + StopLoss_Points;

   MqlTradeRequest req = {};
   MqlTradeResult  res = {};
   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = g_symbol;
   req.volume       = LotSize;
   req.type         = esBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   req.price        = precio;
   req.sl           = slBroker;
   req.tp           = 0;
   req.deviation    = 20;
   req.magic        = MagicNumber;
   req.comment      = "SniperMind Turbo Marker";
   req.type_filling = ORDER_FILLING_IOC;

   if(OrderSend(req, res)) {
      g_ultimoTradeTimeLive = now;
      g_trailPicoLive = 0;
      g_trailActivoLive = false;
      g_barsEnTradeLive = 0;
      g_lastTrailBarTimeLive = 0;
      g_momentumActivoLive = false;
      g_ultimaDireccionLive = direccion;
      Print("SM Turbo LIVE entrada ", direccion, " @ ", DoubleToString(precio, 2),
            " | regimen=", g_regimenActualLive, " | ratio=", DoubleToString(ratio, 2));
   } else {
      Print("SM Turbo LIVE error al abrir: ", res.retcode, " - ", res.comment);
   }
}

bool HayOperacionBotLive()
{
   for(int i = 0; i < PositionsTotal(); i++) {
      if(PositionSelectByTicket(PositionGetTicket(i))) {
         if(PositionGetInteger(POSITION_MAGIC) == MagicNumber &&
            PositionGetString(POSITION_SYMBOL) == g_symbol)
            return true;
      }
   }
   return false;
}

void GestionarTrailingLive()
{
   for(int i = 0; i < PositionsTotal(); i++) {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;

      double entrada = PositionGetDouble(POSITION_PRICE_OPEN);
      long tipo = PositionGetInteger(POSITION_TYPE);
      bool esBuy = (tipo == POSITION_TYPE_BUY);
      double precioVivo = SymbolInfoDouble(g_symbol, esBuy ? SYMBOL_BID : SYMBOL_ASK);
      double ganActual = esBuy ? (precioVivo - entrada) : (entrada - precioVivo);

      if(ganActual > g_trailPicoLive)
         g_trailPicoLive = ganActual;

      MqlRates rates[];
      ArraySetAsSeries(rates, true);
      if(CopyRates(g_symbol, PERIOD_M1, 1, 1, rates) >= 1) {
         if(rates[0].time != g_lastTrailBarTimeLive) {
            g_lastTrailBarTimeLive = rates[0].time;
            g_barsEnTradeLive++;
         }
      }

      if(g_barsEnTradeLive >= MinHoldBars && g_trailPicoLive > 0)
         g_trailActivoLive = true;

      if(!g_trailActivoLive) return;

      g_momentumActivoLive = EvaluarMomentumLive(esBuy);
      double trailEfectivo = g_momentumActivoLive ? Trail_Momentum : g_trailPctActivoLive;
      double nivelCierre = g_trailPicoLive * (1.0 - trailEfectivo / 100.0);

      if(ganActual <= nivelCierre) {
         string modo = g_momentumActivoLive ? "MOMENTUM" : g_regimenActualLive;
         CerrarOperacionLive(ticket, "TRAIL " + modo + " (" + DoubleToString(trailEfectivo, 0) + "%)");
      }
   }
}

bool EvaluarMomentumLive(bool esBuy)
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   if(CopyRates(g_symbol, PERIOD_M1, 1, MomentumBars, rates) < MomentumBars)
      return false;

   for(int i = 0; i < MomentumBars; i++) {
      bool esVerde = rates[i].close > rates[i].open;
      if(esBuy && !esVerde) return false;
      if(!esBuy && esVerde) return false;
   }
   return true;
}

void CerrarOperacionLive(ulong ticket, string motivo)
{
   if(!PositionSelectByTicket(ticket)) return;

   MqlTradeRequest req = {};
   MqlTradeResult  res = {};
   long tipo = PositionGetInteger(POSITION_TYPE);
   double precio = SymbolInfoDouble(g_symbol, tipo == POSITION_TYPE_BUY ? SYMBOL_BID : SYMBOL_ASK);

   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = g_symbol;
   req.volume       = PositionGetDouble(POSITION_VOLUME);
   req.type         = (tipo == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   req.price        = precio;
   req.deviation    = 20;
   req.magic        = MagicNumber;
   req.position     = ticket;
   req.type_filling = ORDER_FILLING_IOC;

   if(OrderSend(req, res)) {
      Print("SM Turbo LIVE cierre @ ", DoubleToString(precio, 2), " | ", motivo);
      g_trailPicoLive = 0;
      g_trailActivoLive = false;
      g_barsEnTradeLive = 0;
      g_lastTrailBarTimeLive = 0;
      g_momentumActivoLive = false;
   } else {
      Print("SM Turbo LIVE error al cerrar: ", res.retcode, " - ", res.comment);
   }
}

void CerrarTodasLasOperacionesLive(string motivo)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol) continue;
      CerrarOperacionLive(ticket, motivo);
   }
}

double CalcularATRSMA(const double &atrBuf[], int index, int period)
{
   if(index - period + 1 < 0)
      return 0;

   double suma = 0;
   for(int j = index - period + 1; j <= index; j++)
      suma += atrBuf[j];

   return suma / period;
}

void DeterminarRegimen(double atrActual, double atrSMA, string &regime, double &regimeRatio, double &thresholdActivo, double &trailBase)
{
   regimeRatio = atrActual / atrSMA;

   if(regimeRatio >= Regimen_Turbo) {
      regime = "TURBO";
      thresholdActivo = Threshold_Turbo;
      trailBase = Trail_Turbo;
   } else if(regimeRatio <= Regimen_Siesta) {
      regime = "SIESTA";
      thresholdActivo = Threshold_Siesta;
      trailBase = Trail_Siesta;
   } else {
      regime = "NORMAL";
      thresholdActivo = Threshold_Normal;
      trailBase = Trail_Normal;
   }
}

bool EvaluarMomentum(const MqlRates &rates[], int index, bool esBuy)
{
   if(index - MomentumBars + 1 < 0)
      return false;

   for(int i = index - MomentumBars + 1; i <= index; i++) {
      bool esVerde = rates[i].close > rates[i].open;
      if(esBuy && !esVerde) return false;
      if(!esBuy && esVerde) return false;
   }
   return true;
}

void GestionarTradeSimulado(SimTrade &trade, const MqlRates &rates[], int index)
{
   double favorable = trade.isBuy
      ? rates[index].high - trade.entryPrice
      : trade.entryPrice - rates[index].low;

   if(favorable > trade.trailPeak)
      trade.trailPeak = favorable;

   trade.barsInTrade++;

   if(!trade.trailActive && trade.barsInTrade >= MinHoldBars && trade.trailPeak > 0)
      trade.trailActive = true;

   double stopPrice = trade.isBuy
      ? trade.entryPrice - StopLoss_Points
      : trade.entryPrice + StopLoss_Points;

   bool stopHit = trade.isBuy
      ? (rates[index].low <= stopPrice)
      : (rates[index].high >= stopPrice);
   if(stopHit) {
      CerrarTrade(trade, stopPrice, rates[index].time, "STOP LOSS");
      return;
   }

   if(!trade.trailActive)
      return;

   trade.momentumActive = EvaluarMomentum(rates, index, trade.isBuy);
   double trailEfectivo = trade.momentumActive ? Trail_Momentum : trade.trailPctBase;
   double nivelCierre = trade.trailPeak * (1.0 - trailEfectivo / 100.0);
   double ganCierre = trade.isBuy
      ? rates[index].close - trade.entryPrice
      : trade.entryPrice - rates[index].close;

   if(ganCierre <= nivelCierre) {
      string modo = trade.momentumActive ? "MOMENTUM" : trade.regime;
      CerrarTrade(trade, rates[index].close, rates[index].time,
                  "TRAIL " + modo + " (" + DoubleToString(trailEfectivo, 0) + "%)");
   }
}

void CerrarTrade(SimTrade &trade, double exitPrice, datetime exitTime, string reason)
{
   trade.active = false;
   trade.exitPrice = exitPrice;
   trade.exitTime = exitTime;
   trade.exitReason = reason;
}

void ResetTrade(SimTrade &trade)
{
   trade.active = false;
   trade.isBuy = false;
   trade.entryTime = 0;
   trade.entryPrice = 0;
   trade.exitPrice = 0;
   trade.exitTime = 0;
   trade.trailPeak = 0;
   trade.trailActive = false;
   trade.momentumActive = false;
   trade.barsInTrade = 0;
   trade.direction = "";
   trade.exitReason = "";
   trade.regime = "";
   trade.regimeRatio = 0;
   trade.thresholdAtEntry = 0;
   trade.trailPctBase = 0;
   trade.bodyAtrRatio = 0;
   trade.atrAtEntry = 0;
}

void RegistrarTradeCerrado(const SimTrade &trade, int &totalTrades, int &totalWins, double &totalPoints, string &report, string &summary)
{
   if(!DireccionPermitidaLive(trade.direction))
      return;

   int listIndex = ArraySize(g_tradeList);
   ArrayResize(g_tradeList, listIndex + 1);
   g_tradeList[listIndex] = trade;

   totalTrades++;
   double points = trade.isBuy ? (trade.exitPrice - trade.entryPrice) : (trade.entryPrice - trade.exitPrice);
   double pnlMoney = CalcularPnLMoney(trade);
   totalPoints += points;
   if(points > 0)
      totalWins++;

   DibujarTrade(trade, totalTrades);
   Print(ResumenTrade(trade, totalTrades));

   report += IntegerToString(totalTrades) + ","
          + trade.direction + ","
          + TimeToString(trade.entryTime, TIME_DATE | TIME_MINUTES) + ","
          + DoubleToString(trade.entryPrice, 2) + ","
          + TimeToString(trade.exitTime, TIME_DATE | TIME_MINUTES) + ","
          + DoubleToString(trade.exitPrice, 2) + ","
          + DoubleToString(points, 2) + ","
          + DoubleToString(pnlMoney, 2) + ","
          + trade.exitReason + ","
          + trade.regime + ","
          + DoubleToString(trade.regimeRatio, 2) + ","
          + DoubleToString(trade.thresholdAtEntry, 1) + ","
          + DoubleToString(trade.trailPctBase, 0) + ","
          + (trade.momentumActive ? "true" : "false") + ","
          + DoubleToString(trade.bodyAtrRatio, 2) + ","
          + DoubleToString(trade.atrAtEntry, 4) + "\n";

   summary += "#" + IntegerToString(totalTrades)
           + " " + trade.direction
           + " " + trade.regime
           + " IN " + TimeToString(trade.entryTime, TIME_MINUTES)
           + " / local " + HoraLocalTexto(trade.entryTime)
           + " (" + HaceCuanto(trade.entryTime) + ")"
           + " @" + DoubleToString(trade.entryPrice, 2)
           + " | OUT " + TimeToString(trade.exitTime, TIME_MINUTES)
           + " / local " + HoraLocalTexto(trade.exitTime)
           + " (" + HaceCuanto(trade.exitTime) + ")"
           + " @" + DoubleToString(trade.exitPrice, 2)
           + " | " + trade.exitReason
           + " | " + DoubleToString(points, 2)
           + " | $" + DoubleToString(pnlMoney, 2)
           + "\n";
}

void CrearBotonesNavegacion()
{
   CrearBoton("BTN_PREV", "Prev", 10, 30);
   CrearBoton("BTN_NEXT", "Next", 80, 30);
   CrearBoton("BTN_TOGGLE", g_showSummaryText ? "Hide Text" : "Show Text", 150, 30);
   CrearEtiqueta("BTN_STATUS", TextoTradeActual(), 230, 35, clrWhite);
}

void CrearBoton(string suffix, string text, int x, int y)
{
   string name = g_prefix + suffix;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);

   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, 60);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, 22);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clrDimGray);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
}

void CrearEtiqueta(string suffix, string text, int x, int y, color clr)
{
   string name = g_prefix + suffix;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);

   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
}

string TextoTradeActual()
{
   int count = ArraySize(g_tradeList);
   if(count <= 0 || g_currentTradeIndex < 0 || g_currentTradeIndex >= count)
      return "Sin trade seleccionado";

   SimTrade trade = g_tradeList[g_currentTradeIndex];
   double pnlMoney = CalcularPnLMoney(trade);
   return "Trade " + IntegerToString(g_currentTradeIndex + 1) + "/" + IntegerToString(count)
      + " | " + trade.direction + " " + trade.regime
      + " | IN " + HoraLocalTexto(trade.entryTime)
      + " | OUT " + HoraLocalTexto(trade.exitTime)
      + " | $" + DoubleToString(pnlMoney, 2);
}

void ActualizarTextoPantalla()
{
   string extra = "";
   if(ArraySize(g_tradeList) > 0)
      extra = "\nSeleccionado: " + TextoTradeActual();
   else if(StringLen(g_summaryText) == 0)
      extra = "\nSin trades en la ventana analizada.";

   if(g_showSummaryText && StringLen(g_summaryText) > 0)
      Comment(g_headerText + extra + "\n" + g_summaryText);
   else
      Comment(g_headerText + extra);

   CrearBoton("BTN_TOGGLE", g_showSummaryText ? "Hide Text" : "Show Text", 150, 30);
   CrearEtiqueta("BTN_STATUS", TextoTradeActual(), 230, 35, clrWhite);
}

void EnfocarTradeActual()
{
   int count = ArraySize(g_tradeList);
   if(count <= 0 || g_currentTradeIndex < 0 || g_currentTradeIndex >= count)
      return;

   ChartSetInteger(0, CHART_AUTOSCROLL, false);

   SimTrade trade = g_tradeList[g_currentTradeIndex];
   int entryShift = iBarShift(g_symbol, PERIOD_M1, trade.entryTime, false);
   int exitShift  = iBarShift(g_symbol, PERIOD_M1, trade.exitTime, false);
   if(entryShift < 0 || exitShift < 0)
      return;

   int startShift = MathMax(entryShift + FocusBarsBeforeTrade, 0);
   int endShift   = MathMax(exitShift - FocusBarsAfterTrade, 0);
   if(endShift > startShift) {
      int tmp = startShift;
      startShift = endShift;
      endShift = tmp;
   }

   int targetBars = startShift - endShift + 1;
   if(targetBars < 12)
      targetBars = 12;

   AjustarZoomObjetivo(targetBars);

   long visibleBars = ChartGetInteger(0, CHART_VISIBLE_BARS, 0);
   if(visibleBars <= 0)
      visibleBars = targetBars;

   int shiftFromEnd = startShift;
   int spareBars = (int)visibleBars - targetBars;
   if(spareBars > 0)
      shiftFromEnd += spareBars / 2;

   ChartNavigate(0, CHART_END, shiftFromEnd);
   ChartRedraw(0);
}

void AjustarZoomObjetivo(int targetBars)
{
   int bestScale = (int)ChartGetInteger(0, CHART_SCALE, 0);
   long bestDiff = 1000000;

   for(int scale = 0; scale <= 5; scale++) {
      ChartSetInteger(0, CHART_SCALE, scale);
      ChartRedraw(0);
      long visibleBars = ChartGetInteger(0, CHART_VISIBLE_BARS, 0);
      long diff = MathAbs(visibleBars - targetBars);
      if(diff < bestDiff) {
         bestDiff = diff;
         bestScale = scale;
      }
   }

   ChartSetInteger(0, CHART_SCALE, bestScale);
}

string ResumenTrade(const SimTrade &trade, int index)
{
   double points = trade.isBuy ? (trade.exitPrice - trade.entryPrice) : (trade.entryPrice - trade.exitPrice);
   return "SM Turbo trade #" + IntegerToString(index)
      + " " + trade.direction
      + " " + trade.regime
      + " entrada=" + DoubleToString(trade.entryPrice, 2)
      + " @" + TimeToString(trade.entryTime, TIME_DATE | TIME_MINUTES)
      + " salida=" + DoubleToString(trade.exitPrice, 2)
      + " @" + TimeToString(trade.exitTime, TIME_DATE | TIME_MINUTES)
      + " resultado=" + DoubleToString(points, 2)
      + " motivo=" + trade.exitReason
      + " ratio=" + DoubleToString(trade.bodyAtrRatio, 2);
}

void DibujarTrade(const SimTrade &trade, int index)
{
   string base = g_prefix + IntegerToString(index) + "_";
   color entryColor = trade.isBuy ? clrLime : clrTomato;
   color exitColor  = trade.isBuy ? clrDeepSkyBlue : clrGold;

   string entryName = base + "ENTRY";
   if(!ObjectCreate(0, entryName, OBJ_ARROW, 0, trade.entryTime, trade.entryPrice))
      Print("SM Turbo marcador: fallo creando ", entryName, " err=", GetLastError());
   ObjectSetInteger(0, entryName, OBJPROP_ARROWCODE, trade.isBuy ? 233 : 234);
   ObjectSetInteger(0, entryName, OBJPROP_COLOR, entryColor);
   ObjectSetInteger(0, entryName, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, entryName, OBJPROP_BACK, false);

   string exitName = base + "EXIT";
   if(!ObjectCreate(0, exitName, OBJ_ARROW, 0, trade.exitTime, trade.exitPrice))
      Print("SM Turbo marcador: fallo creando ", exitName, " err=", GetLastError());
   ObjectSetInteger(0, exitName, OBJPROP_ARROWCODE, 251);
   ObjectSetInteger(0, exitName, OBJPROP_COLOR, exitColor);
   ObjectSetInteger(0, exitName, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, exitName, OBJPROP_BACK, false);

   string lineName = base + "LINE";
   if(!ObjectCreate(0, lineName, OBJ_TREND, 0, trade.entryTime, trade.entryPrice, trade.exitTime, trade.exitPrice))
      Print("SM Turbo marcador: fallo creando ", lineName, " err=", GetLastError());
   ObjectSetInteger(0, lineName, OBJPROP_COLOR, entryColor);
   ObjectSetInteger(0, lineName, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, lineName, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, lineName, OBJPROP_BACK, false);

   string textName = base + "TEXT";
   string label = "#" + IntegerToString(index)
      + " " + trade.direction
      + " " + trade.regime
      + " IN " + DoubleToString(trade.entryPrice, 2)
      + " OUT " + DoubleToString(trade.exitPrice, 2);
   if(!ObjectCreate(0, textName, OBJ_TEXT, 0, trade.exitTime, trade.exitPrice))
      Print("SM Turbo marcador: fallo creando ", textName, " err=", GetLastError());
   ObjectSetString(0, textName, OBJPROP_TEXT, label);
   ObjectSetInteger(0, textName, OBJPROP_COLOR, exitColor);
   ObjectSetInteger(0, textName, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, textName, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);

}

void GuardarReporte(const string report)
{
   int fh = FileOpen(ReportFileName, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(fh == INVALID_HANDLE) {
      Print("SM Turbo marcador: no se pudo escribir reporte ", ReportFileName, ". Error ", GetLastError());
      return;
   }

   FileWriteString(fh, report);
   FileClose(fh);
   Print("SM Turbo marcador: reporte guardado en Common/Files/", ReportFileName);
}

string HaceCuanto(datetime eventTime)
{
   int elapsed = (int)(TimeCurrent() - eventTime);
   if(elapsed < 0)
      elapsed = 0;

   double hours = elapsed / 3600.0;
   if(hours >= 1.0)
      return "hace " + DoubleToString(hours, 1) + "h";

   double minutes = elapsed / 60.0;
   return "hace " + DoubleToString(minutes, 0) + "m";
}

double CalcularPnLMoney(const SimTrade &trade)
{
   double profit = 0.0;
   ENUM_ORDER_TYPE orderType = trade.isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(OrderCalcProfit(orderType, g_symbol, LotSize, trade.entryPrice, trade.exitPrice, profit))
      return profit;
   return 0.0;
}

string TextoModoEjecucion()
{
   return (ModoEjecucion == MODE_AUTO_TRADE) ? "OPERAR" : "MARCAR";
}

string TextoDireccionPermitida()
{
   if(DireccionPermitida == DIR_LONG_ONLY) return "LONG";
   if(DireccionPermitida == DIR_SHORT_ONLY) return "SHORT";
   return "AMBAS";
}

string HoraLocalTexto(datetime serverTime)
{
   datetime localTime = serverTime + ServerToLocalOffsetHours * 3600;
   return TimeToString(localTime, TIME_MINUTES);
}

void DibujarGuiasHorarias(datetime startTime, datetime endTime)
{
   MqlDateTime dt;
   TimeToStruct(startTime, dt);
   dt.min = 0;
   dt.sec = 0;
   datetime currentHour = StructToTime(dt);
   if(currentHour < startTime)
      currentHour += 3600;

   double maxPrice = ChartGetDouble(0, CHART_PRICE_MAX, 0);
   double minPrice = ChartGetDouble(0, CHART_PRICE_MIN, 0);
   double textPrice = minPrice + (maxPrice - minPrice) * 0.20;

   while(currentHour <= endTime) {
      string suffix = IntegerToString((int)currentHour);
      string lineName = g_prefix + "HLINE_" + suffix;
      string textName = g_prefix + "HTEXT_" + suffix;

      if(!ObjectCreate(0, lineName, OBJ_VLINE, 0, currentHour, 0))
         Print("SM Turbo marcador: fallo creando ", lineName, " err=", GetLastError());
      ObjectSetInteger(0, lineName, OBJPROP_COLOR, clrSilver);
      ObjectSetInteger(0, lineName, OBJPROP_STYLE, STYLE_DOT);
      ObjectSetInteger(0, lineName, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, lineName, OBJPROP_BACK, true);

      if(!ObjectCreate(0, textName, OBJ_TEXT, 0, currentHour, textPrice))
         Print("SM Turbo marcador: fallo creando ", textName, " err=", GetLastError());
      ObjectSetString(0, textName, OBJPROP_TEXT, HoraLocalTexto(currentHour));
      ObjectSetInteger(0, textName, OBJPROP_COLOR, clrSilver);
      ObjectSetInteger(0, textName, OBJPROP_FONTSIZE, 7);
      ObjectSetInteger(0, textName, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);

      currentHour += 3600;
   }
}

void LimpiarObjetos()
{
   int total = ObjectsTotal(0, 0, -1);
   for(int i = total - 1; i >= 0; i--) {
      string name = ObjectName(0, i, 0, -1);
      if(StringFind(name, g_prefix) == 0)
         ObjectDelete(0, name);
   }
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK)
      return;

   if(sparam == g_prefix + "BTN_NEXT") {
      if(ArraySize(g_tradeList) <= 0) return;
      if(g_currentTradeIndex < ArraySize(g_tradeList) - 1)
         g_currentTradeIndex++;
      ActualizarTextoPantalla();
      EnfocarTradeActual();
      return;
   }

   if(sparam == g_prefix + "BTN_PREV") {
      if(ArraySize(g_tradeList) <= 0) return;
      if(g_currentTradeIndex > 0)
         g_currentTradeIndex--;
      ActualizarTextoPantalla();
      EnfocarTradeActual();
      return;
   }

   if(sparam == g_prefix + "BTN_TOGGLE") {
      g_showSummaryText = !g_showSummaryText;
      ActualizarTextoPantalla();
      ChartRedraw(0);
      return;
   }
}
