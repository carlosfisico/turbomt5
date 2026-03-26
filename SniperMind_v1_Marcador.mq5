//+------------------------------------------------------------------+
//|  SniperMind_v1_Marcador.mq5                                      |
//|  Simula SniperMind v1 sobre el ultimo dia sin enviar ordenes     |
//|  Dibuja entradas y salidas detectadas en el grafico M1           |
//+------------------------------------------------------------------+
#property strict

input string GoldSymbol          = "";
input double LotSize             = 0.10;
input int    ATR_Period          = 14;
input double BodyATR_Threshold   = 3.0;
input double TrailingPct         = 30.0;
input int    MinHoldBars         = 5;
input double StopLoss_Points     = 100.0;
input int    CooldownMinutes     = 15;
input bool   CierreViernes       = true;
input int    MaxConsecSameDir    = 2;
input int    LookbackHours       = 24;
input bool   LimpiarMarcasPrevias = true;
input string ReportFileName      = "SniperMind_v1_signals_lastday.csv";
input int    ServerToLocalOffsetHours = -8;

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
   int      barsInTrade;
   string   direction;
   string   exitReason;
   double   bodyAtrRatio;
   double   atrAtEntry;
};

string g_prefix = "SMV1_MARK_";
datetime g_lastProcessedBar = 0;
string   g_symbol = "";

int OnInit()
{
   g_symbol = (StringLen(GoldSymbol) > 0) ? GoldSymbol : _Symbol;

   if(_Period != PERIOD_M1)
      Print("SMV1 marcador: recomendado usar grafico M1 para que las marcas coincidan.");

   Print("SMV1 marcador: simbolo activo=", g_symbol, " timeframe=", EnumToString((ENUM_TIMEFRAMES)_Period));
   ProcesarUltimoDia();
   return(INIT_SUCCEEDED);
}

void OnTick()
{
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
      Print("SMV1 marcador: no se pudo leer la ultima vela de ", g_symbol);
      return;
   }
   g_lastProcessedBar = latest[0].time;

   if(LimpiarMarcasPrevias)
      LimpiarObjetos();

   datetime endTime = TimeCurrent();
   datetime startTime = endTime - LookbackHours * 3600;

   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int copiedRates = CopyRates(g_symbol, PERIOD_M1, startTime - (ATR_Period + 5) * 60, endTime, rates);
   if(copiedRates <= ATR_Period + 5) {
      Comment("SMV1: sin suficientes velas M1 para ", g_symbol);
      Print("SMV1 marcador: no hubo suficientes velas M1 para procesar.");
      return;
   }

   int hATR = iATR(g_symbol, PERIOD_M1, ATR_Period);
   if(hATR == INVALID_HANDLE) {
      Comment("SMV1: no se pudo crear ATR para ", g_symbol);
      Print("SMV1 marcador: no se pudo crear ATR. Error ", GetLastError());
      return;
   }

   double atrBuf[];
   ArraySetAsSeries(atrBuf, false);
   int copiedATR = CopyBuffer(hATR, 0, 0, copiedRates, atrBuf);
   IndicatorRelease(hATR);
   if(copiedATR != copiedRates) {
      Comment("SMV1: ATR incompleto para ", g_symbol);
      Print("SMV1 marcador: ATR incompleto. Velas=", copiedRates, " ATR=", copiedATR);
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
   string report = "index,direction,entry_time,entry_price,exit_time,exit_price,points,pnl_money,reason,body_atr_ratio,atr_entry\n";
   string summary = "";

   for(int i = 1; i < copiedRates; i++) {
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

      if(i >= copiedATR || atrBuf[i] <= 0)
         continue;

      double body = MathAbs(rates[i].close - rates[i].open);
      double ratio = body / atrBuf[i];
      if(ratio < BodyATR_Threshold)
         continue;

      string direccion = (rates[i].close > rates[i].open) ? "BUY" : "SELL";

      if(direccion == ultimaDireccion) {
         consecSameDir++;
         if(consecSameDir >= MaxConsecSameDir)
            continue;
      } else {
         consecSameDir = 0;
      }

      trade.active       = true;
      trade.isBuy        = (direccion == "BUY");
      trade.entryTime    = rates[i + 1 < copiedRates ? i + 1 : i].time;
      trade.entryPrice   = rates[i + 1 < copiedRates ? i + 1 : i].open;
      trade.direction    = direccion;
      trade.bodyAtrRatio = ratio;
      trade.atrAtEntry   = atrBuf[i];
      trade.trailPeak    = 0;
      trade.trailActive  = false;
      trade.barsInTrade  = 0;
      trade.exitPrice    = 0;
      trade.exitTime     = 0;
      trade.exitReason   = "";

      ultimaDireccion = direccion;
      ultimoTradeTime = trade.entryTime;
   }

   if(trade.active) {
      CerrarTrade(trade, rates[copiedRates - 1].close, rates[copiedRates - 1].time, "FIN DE VENTANA");
      RegistrarTradeCerrado(trade, totalTrades, totalWins, totalPoints, report, summary);
   }

   GuardarReporte(report);
   string header = "SMV1 " + g_symbol
                 + " | trades=" + IntegerToString(totalTrades)
                 + " wins=" + IntegerToString(totalWins)
                 + " puntos=" + DoubleToString(totalPoints, 2)
                 + " | lookback=" + IntegerToString(LookbackHours) + "h";
   if(totalTrades == 0)
      Comment(header + "\nSin trades en la ventana analizada.");
   else
      Comment(header + "\n" + summary);

   DibujarGuiasHorarias(startTime, endTime);
   Print("SMV1 marcador resumen: trades=", totalTrades,
         " wins=", totalWins,
         " puntos=", DoubleToString(totalPoints, 2));
   ChartRedraw(0);
}

void GestionarTradeSimulado(SimTrade &trade, MqlRates &rates[], int index)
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

   double nivelCierre = trade.trailPeak * (1.0 - TrailingPct / 100.0);
   double ganCierre = trade.isBuy
      ? rates[index].close - trade.entryPrice
      : trade.entryPrice - rates[index].close;

   if(ganCierre <= nivelCierre)
      CerrarTrade(trade, rates[index].close, rates[index].time, "TRAIL");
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
   trade.barsInTrade = 0;
   trade.direction = "";
   trade.exitReason = "";
   trade.bodyAtrRatio = 0;
   trade.atrAtEntry = 0;
}

void RegistrarTradeCerrado(const SimTrade &trade, int &totalTrades, int &totalWins, double &totalPoints, string &report, string &summary)
{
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
          + DoubleToString(trade.bodyAtrRatio, 2) + ","
          + DoubleToString(trade.atrAtEntry, 4) + "\n";

   summary += "#" + IntegerToString(totalTrades)
           + " " + trade.direction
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

string ResumenTrade(const SimTrade &trade, int index)
{
   double points = trade.isBuy ? (trade.exitPrice - trade.entryPrice) : (trade.entryPrice - trade.exitPrice);
   return "SMV1 trade #" + IntegerToString(index)
      + " " + trade.direction
      + " entrada=" + DoubleToString(trade.entryPrice, 2)
      + " @" + TimeToString(trade.entryTime, TIME_DATE | TIME_MINUTES)
      + " salida=" + DoubleToString(trade.exitPrice, 2)
      + " @" + TimeToString(trade.exitTime, TIME_DATE | TIME_MINUTES)
      + " resultado=" + DoubleToString(points, 2)
      + " motivo=" + trade.exitReason
      + " body/atr=" + DoubleToString(trade.bodyAtrRatio, 2);
}

void DibujarTrade(const SimTrade &trade, int index)
{
   string base = g_prefix + IntegerToString(index) + "_";
   color entryColor = trade.isBuy ? clrLime : clrTomato;
   color exitColor  = trade.isBuy ? clrDeepSkyBlue : clrGold;

   string entryName = base + "ENTRY";
   if(!ObjectCreate(0, entryName, OBJ_ARROW, 0, trade.entryTime, trade.entryPrice))
      Print("SMV1 marcador: fallo creando ", entryName, " err=", GetLastError());
   ObjectSetInteger(0, entryName, OBJPROP_ARROWCODE, trade.isBuy ? 233 : 234);
   ObjectSetInteger(0, entryName, OBJPROP_COLOR, entryColor);
   ObjectSetInteger(0, entryName, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, entryName, OBJPROP_BACK, false);

   string exitName = base + "EXIT";
   if(!ObjectCreate(0, exitName, OBJ_ARROW, 0, trade.exitTime, trade.exitPrice))
      Print("SMV1 marcador: fallo creando ", exitName, " err=", GetLastError());
   ObjectSetInteger(0, exitName, OBJPROP_ARROWCODE, 251);
   ObjectSetInteger(0, exitName, OBJPROP_COLOR, exitColor);
   ObjectSetInteger(0, exitName, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, exitName, OBJPROP_BACK, false);

   string lineName = base + "LINE";
   if(!ObjectCreate(0, lineName, OBJ_TREND, 0, trade.entryTime, trade.entryPrice, trade.exitTime, trade.exitPrice))
      Print("SMV1 marcador: fallo creando ", lineName, " err=", GetLastError());
   ObjectSetInteger(0, lineName, OBJPROP_COLOR, entryColor);
   ObjectSetInteger(0, lineName, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, lineName, OBJPROP_RAY_RIGHT, false);
    ObjectSetInteger(0, lineName, OBJPROP_BACK, false);

   string textName = base + "TEXT";
   string label = "#" + IntegerToString(index)
      + " " + trade.direction
      + " IN " + DoubleToString(trade.entryPrice, 2)
      + " OUT " + DoubleToString(trade.exitPrice, 2);
   if(!ObjectCreate(0, textName, OBJ_TEXT, 0, trade.exitTime, trade.exitPrice))
      Print("SMV1 marcador: fallo creando ", textName, " err=", GetLastError());
   ObjectSetString(0, textName, OBJPROP_TEXT, label);
   ObjectSetInteger(0, textName, OBJPROP_COLOR, exitColor);
   ObjectSetInteger(0, textName, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, textName, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);

}

void GuardarReporte(const string report)
{
   int fh = FileOpen(ReportFileName, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(fh == INVALID_HANDLE) {
      Print("SMV1 marcador: no se pudo escribir reporte ", ReportFileName, ". Error ", GetLastError());
      return;
   }

   FileWriteString(fh, report);
   FileClose(fh);
   Print("SMV1 marcador: reporte guardado en Common/Files/", ReportFileName);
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
         Print("SMV1 marcador: fallo creando ", lineName, " err=", GetLastError());
      ObjectSetInteger(0, lineName, OBJPROP_COLOR, clrSilver);
      ObjectSetInteger(0, lineName, OBJPROP_STYLE, STYLE_DOT);
      ObjectSetInteger(0, lineName, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, lineName, OBJPROP_BACK, true);

      if(!ObjectCreate(0, textName, OBJ_TEXT, 0, currentHour, textPrice))
         Print("SMV1 marcador: fallo creando ", textName, " err=", GetLastError());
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
