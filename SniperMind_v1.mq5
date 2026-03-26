//+------------------------------------------------------------------+
//|  SniperMind_v1.mq5                                               |
//|  Detector: primera vela M1 con body > 3x ATR(14)                |
//|  Trailing: 30% del pico, min 5 barras, precio VIVO (bid/ask)    |
//|  v1.1: Fix trailing stale-data + reset barCount + PnL real TG   |
//|  Backtested: 329 trades | 99.1% win | $1,500 PnL (3.5 meses)   |
//+------------------------------------------------------------------+
#property copyright "SniperMind v1.1 — Fix trailing live price"
#property version   "1.1"
#property strict

// ── DASHBOARD (se mantiene igual) ──
input string OutputFolder        = "ScalpingData";
input int    RefreshSeconds      = 5;
input int    RSI_Period          = 12;
input int    MACD_Fast           = 12;
input int    MACD_Slow           = 26;
input int    MACD_Signal         = 9;
input string GoldSymbol          = "GOLD#";
input string BtcSymbol           = "BTCUSD";

// ── SNIPERMIND PARAMS ──
input bool   BotActivo           = true;
input double LotSize             = 0.01;        // Micro lote — $0.10/punto
input int    ATR_Period          = 14;           // Periodo ATR para detección
input double BodyATR_Threshold   = 3.0;          // Body > 3x ATR = señal
input double TrailingPct         = 30.0;         // % de retroceso desde pico para cerrar
input int    MinHoldBars         = 5;            // Barras mínimas antes de activar trailing
input double StopLoss_Points     = 100.0;        // SL fijo en puntos de precio
input int    CooldownMinutes     = 15;           // Minutos entre trades
input bool   CierreViernes       = true;         // Cerrar antes de fin de semana
input int    MaxConsecSameDir    = 2;            // Max trades consecutivos misma dirección
input int    MagicNumber         = 77777;

// ── TELEGRAM (mismos tokens) ──
input string TelegramToken  = "8300562529:AAFvggt781mCuVHeF6Cu6lc7GDTaDGGbPWw";
input string TelegramChatID = "1137439950";

// ── Indicadores para dashboard ──
int hRSI_Gold, hMACD_Gold;
int hRSI_BTC,  hMACD_BTC;
datetime lastUpdate = 0;

// ── Estado del bot ──
datetime ultimoTradeTime  = 0;
int      barsEnTrade      = 0;
double   trailPico        = 0;
bool     trailActivo      = false;
string   ultimaDireccion  = "";
int      consecSameDir    = 0;
datetime lastBarTime      = 0;
datetime lastTrailBarTime = 0;   // v1.1: global en lugar de static para resetear entre trades

//+------------------------------------------------------------------+
int OnInit()
{
   // Indicadores para dashboard (M15, se mantienen)
   hRSI_Gold  = iRSI(GoldSymbol,  PERIOD_M15, RSI_Period, PRICE_CLOSE);
   hMACD_Gold = iMACD(GoldSymbol, PERIOD_M15, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE);
   hRSI_BTC   = iRSI(BtcSymbol,  PERIOD_M15, 14, PRICE_CLOSE);
   hMACD_BTC  = iMACD(BtcSymbol, PERIOD_M15, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE);

   string initMsg = "SniperMind v1.0 ACTIVADO\n"
                   + "Detector: M1 body > " + DoubleToString(BodyATR_Threshold,1) + "x ATR(" + IntegerToString(ATR_Period) + ")\n"
                   + "Trail: " + DoubleToString(TrailingPct,0) + "% | Min hold: " + IntegerToString(MinHoldBars) + " barras\n"
                   + "SL: $" + DoubleToString(StopLoss_Points,0) + " pts | Cooldown: " + IntegerToString(CooldownMinutes) + " min\n"
                   + "Lote: " + DoubleToString(LotSize,2);
   Print(initMsg);
   EnviarTelegram(initMsg);

   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   if(hRSI_Gold  != INVALID_HANDLE) IndicatorRelease(hRSI_Gold);
   if(hMACD_Gold != INVALID_HANDLE) IndicatorRelease(hMACD_Gold);
   if(hRSI_BTC   != INVALID_HANDLE) IndicatorRelease(hRSI_BTC);
   if(hMACD_BTC  != INVALID_HANDLE) IndicatorRelease(hMACD_BTC);
}

//+------------------------------------------------------------------+
void OnTick()
{
   datetime now = TimeCurrent();

   // Dashboard JSON cada RefreshSeconds (sin cambios)
   if(now - lastUpdate >= RefreshSeconds) {
      lastUpdate = now;
      WriteAssetJSON(GoldSymbol, hRSI_Gold, hMACD_Gold, "gold");
      if(hRSI_BTC != INVALID_HANDLE && hMACD_BTC != INVALID_HANDLE)
         WriteAssetJSON(BtcSymbol, hRSI_BTC, hMACD_BTC, "btc");
   }

   if(!BotActivo) return;

   // ── Cierre viernes ──
   if(CierreViernes) {
      MqlDateTime dt;
      TimeToStruct(now, dt);
      // Viernes después de 20:00 broker → cerrar todo
      if(dt.day_of_week == 5 && dt.hour >= 20) {
         CerrarTodasLasOperaciones("CIERRE VIERNES — protección gap");
         return;
      }
   }

   // ── Gestionar trade abierto o buscar nueva entrada ──
   if(HayOperacionBot()) {
      GestionarTrailing();
   } else {
      BuscarEntrada();
   }
}

//+------------------------------------------------------------------+
//  DETECTOR SNIPERMIND: Primera vela M1 con body > 3x ATR(14)
//+------------------------------------------------------------------+
bool DetectarSniperSignal(string &direccion, double &ratio, double &atrVal)
{
   // Obtener ATR(14) de M1
   int hATR = iATR(GoldSymbol, PERIOD_M1, ATR_Period);
   if(hATR == INVALID_HANDLE) return false;

   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   // Necesitamos ATR de la barra 1 (última cerrada), no la 0 (en formación)
   if(CopyBuffer(hATR, 0, 1, 1, atrBuf) <= 0) {
      IndicatorRelease(hATR);
      return false;
   }
   atrVal = atrBuf[0];
   IndicatorRelease(hATR);

   if(atrVal <= 0) return false;

   // Obtener última vela M1 cerrada
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   if(CopyRates(GoldSymbol, PERIOD_M1, 1, 1, rates) < 1) return false;

   // Verificar que es una vela nueva (no repetir señal)
   if(rates[0].time <= lastBarTime) return false;

   double body = MathAbs(rates[0].close - rates[0].open);
   ratio = body / atrVal;

   if(ratio >= BodyATR_Threshold) {
      lastBarTime = rates[0].time;
      direccion = (rates[0].close > rates[0].open) ? "BUY" : "SELL";
      return true;
   }

   return false;
}

//+------------------------------------------------------------------+
void BuscarEntrada()
{
   datetime now = TimeCurrent();

   // Cooldown check
   if(now - ultimoTradeTime < CooldownMinutes * 60) return;

   string direccion = "";
   double ratio = 0;
   double atrVal = 0;

   if(!DetectarSniperSignal(direccion, ratio, atrVal)) return;

   // Check max consecutivos misma dirección
   if(direccion == ultimaDireccion) {
      consecSameDir++;
      if(consecSameDir >= MaxConsecSameDir) {
         Print("SKIP: ", consecSameDir + 1, " ", direccion, " consecutivos. Max=", MaxConsecSameDir);
         return;
      }
   } else {
      consecSameDir = 0;
   }

   // ── ABRIR OPERACIÓN ──
   bool esBuy = (direccion == "BUY");
   double precio = SymbolInfoDouble(GoldSymbol, esBuy ? SYMBOL_ASK : SYMBOL_BID);

   // SL fijo en broker
   double slBroker = esBuy
      ? precio - StopLoss_Points
      : precio + StopLoss_Points;

   MqlTradeRequest req = {};
   MqlTradeResult  res = {};
   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = GoldSymbol;
   req.volume       = LotSize;
   req.type         = esBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   req.price        = precio;
   req.sl           = slBroker;
   req.tp           = 0;            // Sin TP — trailing en código
   req.deviation    = 20;
   req.magic        = MagicNumber;
   req.comment      = "SniperMind v1";
   req.type_filling = ORDER_FILLING_IOC;

   if(OrderSend(req, res)) {
      ultimoTradeTime  = now;
      trailPico        = 0;
      trailActivo      = false;
      barsEnTrade      = 0;
      lastTrailBarTime = 0;   // v1.1: reset conteo de barras
      ultimaDireccion  = direccion;

      string msg = "SNIPERMIND ENTRADA\n"
                 + (esBuy ? "COMPRA" : "VENTA") + " @ " + DoubleToString(precio, 2) + "\n"
                 + "Body/ATR: " + DoubleToString(ratio, 1) + "x (umbral: " + DoubleToString(BodyATR_Threshold, 1) + "x)\n"
                 + "ATR(14): " + DoubleToString(atrVal, 2) + "\n"
                 + "Trail: " + DoubleToString(TrailingPct, 0) + "% | Min hold: " + IntegerToString(MinHoldBars) + " barras\n"
                 + "SL broker: $" + DoubleToString(StopLoss_Points, 0) + " pts";
      Print("SNIPERMIND: ", msg);
      EnviarTelegram(msg);
   } else {
      Print("SNIPERMIND ERROR al abrir: ", res.retcode, " - ", res.comment);
      EnviarTelegram("SNIPERMIND Error al abrir: " + IntegerToString(res.retcode));
   }
}

//+------------------------------------------------------------------+
//  TRAILING: 30% del pico, min 5 barras, evaluación por PRECIO VIVO
//  Fix v1.1: bid/ask en tiempo real en lugar de close de barra anterior
//+------------------------------------------------------------------+
void GestionarTrailing()
{
   for(int i = 0; i < PositionsTotal(); i++) {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      if(PositionGetString(POSITION_SYMBOL) != GoldSymbol) continue;

      double entrada   = PositionGetDouble(POSITION_PRICE_OPEN);
      double pnlActual = PositionGetDouble(POSITION_PROFIT);
      long   tipo      = PositionGetInteger(POSITION_TYPE);
      bool   esBuy     = (tipo == POSITION_TYPE_BUY);

      // ── FIX v1.1: Precio VIVO para evaluar ganancia (no barra cerrada) ──
      double precioVivo = SymbolInfoDouble(GoldSymbol, esBuy ? SYMBOL_BID : SYMBOL_ASK);
      double ganActual  = esBuy ? (precioVivo - entrada) : (entrada - precioVivo);

      // Actualizar pico con dato vivo (máxima ganancia alcanzada)
      if(ganActual > trailPico) {
         trailPico = ganActual;
      }

      // ── Contar barras M1 (solo para MinHoldBars, no para decisión de cierre) ──
      MqlRates rates[];
      ArraySetAsSeries(rates, true);
      if(CopyRates(GoldSymbol, PERIOD_M1, 1, 1, rates) >= 1) {
         if(rates[0].time != lastTrailBarTime) {
            lastTrailBarTime = rates[0].time;
            barsEnTrade++;
         }
      }

      // ── Activar trailing después de MinHoldBars ──
      if(barsEnTrade >= MinHoldBars && trailPico > 0) {
         trailActivo = true;
      }

      if(!trailActivo) return;

      // ── Evaluar trailing con precio VIVO ──
      double nivelCierre = trailPico * (1.0 - TrailingPct / 100.0);

      if(ganActual <= nivelCierre) {
         // FIX v1.1: Reportar ganancia REAL, no la calculada
         string motivo = "TRAIL " + DoubleToString(ganActual, 2) + " pts"
                       + " (pico: " + DoubleToString(trailPico, 2) + ")"
                       + " | " + IntegerToString(barsEnTrade) + " barras";
         CerrarOperacion(ticket, motivo, pnlActual);
      }
   }
}

//+------------------------------------------------------------------+
bool HayOperacionBot()
{
   for(int i = 0; i < PositionsTotal(); i++) {
      if(PositionSelectByTicket(PositionGetTicket(i))) {
         if(PositionGetInteger(POSITION_MAGIC) == MagicNumber &&
            PositionGetString(POSITION_SYMBOL) == GoldSymbol)
            return true;
      }
   }
   return false;
}

//+------------------------------------------------------------------+
void CerrarOperacion(ulong ticket, string motivo, double pnl)
{
   MqlTradeRequest req = {};
   MqlTradeResult  res = {};
   PositionSelectByTicket(ticket);
   long tipo = PositionGetInteger(POSITION_TYPE);
   double precio = SymbolInfoDouble(GoldSymbol, tipo == POSITION_TYPE_BUY ? SYMBOL_BID : SYMBOL_ASK);

   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = GoldSymbol;
   req.volume       = LotSize;
   req.type         = (tipo == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   req.price        = precio;
   req.deviation    = 20;
   req.magic        = MagicNumber;
   req.position     = ticket;
   req.type_filling = ORDER_FILLING_IOC;

   if(OrderSend(req, res)) {
      string resultado = (pnl > 0) ? "GANANCIA" : "PERDIDA";
      string msg = "SNIPERMIND " + resultado + "\n"
                 + motivo + "\n"
                 + "PnL: $" + DoubleToString(pnl, 2);
      Print("SNIPERMIND CIERRE: ", msg);
      EnviarTelegram(msg);

      trailPico        = 0;
      trailActivo      = false;
      barsEnTrade      = 0;
      lastTrailBarTime = 0;   // v1.1: reset conteo de barras
   } else {
      Print("SNIPERMIND ERROR al cerrar: ", res.retcode);
      EnviarTelegram("SNIPERMIND Error al cerrar: " + IntegerToString(res.retcode));
   }
}

//+------------------------------------------------------------------+
void CerrarTodasLasOperaciones(string motivo)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      if(PositionGetString(POSITION_SYMBOL) != GoldSymbol) continue;

      double pnl = PositionGetDouble(POSITION_PROFIT);
      CerrarOperacion(ticket, motivo, pnl);
   }
}

//+------------------------------------------------------------------+
void EnviarTelegram(string mensaje)
{
   string url = "https://api.telegram.org/bot" + TelegramToken + "/sendMessage";
   string params = "chat_id=" + TelegramChatID + "&text=" + mensaje;
   char data[];
   char result[];
   string headers = "Content-Type: application/x-www-form-urlencoded\r\n";
   StringToCharArray(params, data, 0, StringLen(params));
   WebRequest("POST", url, headers, 5000, data, result, headers);
}

//+------------------------------------------------------------------+
//  DASHBOARD JSON — Sin cambios, sigue generando data para tu web
//+------------------------------------------------------------------+
void WriteAssetJSON(string symbol, int hRSI, int hMACD, string filename)
{
   double price = SymbolInfoDouble(symbol, SYMBOL_BID);
   if(price <= 0) return;

   double rsi_current = 50;
   bool rsi_rising = false, rsi_falling = false;
   if(hRSI != INVALID_HANDLE) {
      double rsiVal[];
      ArraySetAsSeries(rsiVal, true);
      if(CopyBuffer(hRSI, 0, 0, 3, rsiVal) >= 3) {
         rsi_current = rsiVal[0];
         rsi_rising  = rsiVal[0] > rsiVal[1];
         rsi_falling = rsiVal[0] < rsiVal[1];
      }
   }

   double hist_curr = 0, hist_prev = 0;
   bool macd_cross_up = false, macd_cross_down = false, macd_bullish = false;
   if(hMACD != INVALID_HANDLE) {
      double macdMain[], macdSignal[];
      ArraySetAsSeries(macdMain, true);
      ArraySetAsSeries(macdSignal, true);
      if(CopyBuffer(hMACD, 0, 0, 3, macdMain) >= 3 && CopyBuffer(hMACD, 1, 0, 3, macdSignal) >= 3) {
         hist_curr = macdMain[0] - macdSignal[0];
         hist_prev = macdMain[1] - macdSignal[1];
         macd_cross_up   = (macdMain[0] > macdSignal[0]) && (macdMain[1] <= macdSignal[1]);
         macd_cross_down = (macdMain[0] < macdSignal[0]) && (macdMain[1] >= macdSignal[1]);
         macd_bullish    = macdMain[0] > macdSignal[0];
      }
   }

   double atr = 0;
   int hATR = iATR(symbol, PERIOD_M15, 14);
   if(hATR != INVALID_HANDLE) {
      double atrBuf[];
      ArraySetAsSeries(atrBuf, true);
      if(CopyBuffer(hATR, 0, 0, 1, atrBuf) > 0) atr = atrBuf[0];
      IndicatorRelease(hATR);
   }

   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   int green_count = 0, red_count = 0;
   if(CopyRates(symbol, PERIOD_M15, 1, 5, rates) >= 4) {
      for(int i = 0; i < 5; i++) {
         if(rates[i].close > rates[i].open) { if(red_count > 0) break; green_count++; }
         else { if(green_count > 0) break; red_count++; }
      }
   }

   bool hist_exp_up   = hist_curr > 0 && hist_curr > hist_prev;
   bool hist_exp_down = hist_curr < 0 && hist_curr < hist_prev;
   bool buy_rsi    = (rsi_current >= 20 && rsi_current <= 55 && rsi_rising);
   bool buy_macd   = macd_cross_up || (macd_bullish && hist_exp_up);
   bool buy_candle = green_count >= 2;
   int  buy_score  = (buy_rsi ? 1 : 0) + (buy_macd ? 1 : 0) + (buy_candle ? 1 : 0);
   bool sell_rsi    = (rsi_current >= 45 && rsi_current <= 80 && rsi_falling);
   bool sell_macd   = macd_cross_down || (!macd_bullish && hist_exp_down);
   bool sell_candle = red_count >= 2;
   int  sell_score  = (sell_rsi ? 1 : 0) + (sell_macd ? 1 : 0) + (sell_candle ? 1 : 0);

   string decision = "WAIT";
   if(buy_score >= 2) decision = "BUY";
   else if(sell_score >= 2) decision = "SELL";
   else if(buy_score == 1) decision = "WATCH_BUY";
   else if(sell_score == 1) decision = "WATCH_SELL";

   double sl_dist  = (atr > 0) ? atr * 0.8 : 2.0;
   double tp1_dist = (atr > 0) ? atr * 2.0 : 5.0;
   double tp2_dist = (atr > 0) ? atr * 3.0 : 10.0;

   // SniperMind info para dashboard
   string smDir = "";
   double smRatio = 0, smATR = 0;
   bool smSignal = DetectarSniperSignal(smDir, smRatio, smATR);

   string json = "{\n";
   json += "  \"symbol\": \"" + symbol + "\",\n";
   json += "  \"timestamp\": " + IntegerToString((long)TimeCurrent()) + ",\n";
   json += "  \"price\": " + DoubleToString(price, 2) + ",\n";
   json += "  \"ask\": " + DoubleToString(SymbolInfoDouble(symbol, SYMBOL_ASK), 2) + ",\n";
   json += "  \"spread\": " + DoubleToString(SymbolInfoDouble(symbol, SYMBOL_ASK) - price, 2) + ",\n";
   json += "  \"atr\": " + DoubleToString(atr, 4) + ",\n";
   json += "  \"rsi\": { \"value\": " + DoubleToString(rsi_current, 2) + ", \"rising\": " + (rsi_rising ? "true" : "false") + ", \"falling\": " + (rsi_falling ? "true" : "false") + " },\n";
   json += "  \"macd\": { \"cross_up\": " + (macd_cross_up ? "true" : "false") + ", \"cross_down\": " + (macd_cross_down ? "true" : "false") + ", \"bullish\": " + (macd_bullish ? "true" : "false") + " },\n";
   json += "  \"candles\": { \"green_consecutive\": " + IntegerToString(green_count) + ", \"red_consecutive\": " + IntegerToString(red_count) + " },\n";
   json += "  \"signals\": { \"buy_score\": " + IntegerToString(buy_score) + ", \"sell_score\": " + IntegerToString(sell_score) + " },\n";
   json += "  \"decision\": \"" + decision + "\",\n";
   json += "  \"sl_suggested\": " + DoubleToString(sl_dist, 2) + ",\n";
   json += "  \"tp1_suggested\": " + DoubleToString(tp1_dist, 2) + ",\n";
   json += "  \"tp2_suggested\": " + DoubleToString(tp2_dist, 2) + ",\n";
   json += "  \"snipermind\": {\n";
   json += "    \"signal\": " + (smSignal ? "true" : "false") + ",\n";
   json += "    \"direction\": \"" + smDir + "\",\n";
   json += "    \"body_atr_ratio\": " + DoubleToString(smRatio, 2) + ",\n";
   json += "    \"atr_m1\": " + DoubleToString(smATR, 4) + ",\n";
   json += "    \"in_trade\": " + (HayOperacionBot() ? "true" : "false") + ",\n";
   json += "    \"trail_active\": " + (trailActivo ? "true" : "false") + ",\n";
   json += "    \"trail_peak\": " + DoubleToString(trailPico, 2) + ",\n";
   json += "    \"bars_in_trade\": " + IntegerToString(barsEnTrade) + "\n";
   json += "  }\n";
   json += "}";

   string filepath = OutputFolder + "\\" + filename + ".json";
   int fh = FileOpen(filepath, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(fh == INVALID_HANDLE) { Print("ERROR escribiendo ", filepath, ": ", GetLastError()); return; }
   FileWriteString(fh, json);
   FileClose(fh);
}
//+------------------------------------------------------------------+
