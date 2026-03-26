//+------------------------------------------------------------------+
//|  SniperMind_Turbo.mq5                                           |
//|  v1.2 TURBO — Régimen adaptativo de volatilidad                 |
//|  Detector: M1 body > Nx ATR(14) donde N varía por régimen       |
//|  Trailing: % adaptativo por régimen + boost por momentum         |
//|  Base: v1.1 (precio vivo, barCount global, PnL real TG)         |
//+------------------------------------------------------------------+
#property copyright "SniperMind v1.2 TURBO — Adaptive Volatility Regime"
#property version   "1.2"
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

// ── SNIPERMIND TURBO PARAMS ──
input bool   BotActivo           = true;
input double LotSize             = 0.01;        // Micro lote — $0.10/punto
input int    ATR_Period          = 14;           // Periodo ATR para detección
input int    ATR_SMA_Period      = 50;           // Periodo SMA del ATR para régimen

// Umbrales de régimen (ATR actual / SMA del ATR)
input double Regimen_Turbo       = 1.5;          // > 1.5 = Modo Turbo
input double Regimen_Siesta      = 0.8;          // < 0.8 = Modo Siesta

// Parámetros por régimen — Turbo
input double Threshold_Turbo     = 2.5;          // Body/ATR mínimo en Turbo
input double Trail_Turbo         = 35.0;         // % trailing en Turbo

// Parámetros por régimen — Normal
input double Threshold_Normal    = 3.0;          // Body/ATR mínimo en Normal
input double Trail_Normal        = 30.0;         // % trailing en Normal

// Parámetros por régimen — Siesta
input double Threshold_Siesta    = 3.5;          // Body/ATR mínimo en Siesta
input double Trail_Siesta        = 25.0;         // % trailing en Siesta

// Momentum boost
input double Trail_Momentum      = 40.0;         // % trailing cuando hay momentum post-entrada
input int    MomentumBars        = 3;            // Barras consecutivas en dirección = momentum

// Parámetros fijos
input int    MinHoldBars         = 5;            // Barras mínimas antes de activar trailing
input double StopLoss_Points     = 100.0;        // SL fijo en puntos de precio
input int    CooldownMinutes     = 15;           // Fijo — no adaptativo
input bool   CierreViernes       = true;
input int    MaxConsecSameDir    = 2;
input int    MagicNumber         = 77778;        // Diferente de v1.1 (77777)

// ── TELEGRAM ──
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
datetime lastTrailBarTime = 0;

// ── Estado del régimen ──
string   regimenActual    = "NORMAL";
double   regimenRatio     = 1.0;
double   thresholdActivo  = 3.0;
double   trailPctActivo   = 30.0;
bool     momentumActivo   = false;

// ── Dirección del trade activo (para evaluar momentum) ──
string   tradeDireccion   = "";

//+------------------------------------------------------------------+
int OnInit()
{
   hRSI_Gold  = iRSI(GoldSymbol,  PERIOD_M15, RSI_Period, PRICE_CLOSE);
   hMACD_Gold = iMACD(GoldSymbol, PERIOD_M15, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE);
   hRSI_BTC   = iRSI(BtcSymbol,  PERIOD_M15, 14, PRICE_CLOSE);
   hMACD_BTC  = iMACD(BtcSymbol, PERIOD_M15, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE);

   string initMsg = "SNIPERMIND TURBO v1.2 ACTIVADO\n"
                   + "Regimenes: TURBO(" + DoubleToString(Threshold_Turbo,1) + "x/" + DoubleToString(Trail_Turbo,0) + "%) "
                   + "NORMAL(" + DoubleToString(Threshold_Normal,1) + "x/" + DoubleToString(Trail_Normal,0) + "%) "
                   + "SIESTA(" + DoubleToString(Threshold_Siesta,1) + "x/" + DoubleToString(Trail_Siesta,0) + "%)\n"
                   + "Momentum boost: " + DoubleToString(Trail_Momentum,0) + "% (" + IntegerToString(MomentumBars) + " barras)\n"
                   + "SL: $" + DoubleToString(StopLoss_Points,0) + " pts | Cooldown: " + IntegerToString(CooldownMinutes) + " min\n"
                   + "Lote: " + DoubleToString(LotSize,2) + " | Magic: " + IntegerToString(MagicNumber);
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

   // Dashboard JSON cada RefreshSeconds
   if(now - lastUpdate >= RefreshSeconds) {
      lastUpdate = now;
      WriteAssetJSON(GoldSymbol, hRSI_Gold, hMACD_Gold, "gold_turbo");
      if(hRSI_BTC != INVALID_HANDLE && hMACD_BTC != INVALID_HANDLE)
         WriteAssetJSON(BtcSymbol, hRSI_BTC, hMACD_BTC, "btc_turbo");
   }

   if(!BotActivo) return;

   // ── Actualizar régimen de volatilidad cada tick ──
   ActualizarRegimen();

   // ── Cierre viernes ──
   if(CierreViernes) {
      MqlDateTime dt;
      TimeToStruct(now, dt);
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
//  RÉGIMEN DE VOLATILIDAD: ATR actual vs SMA(50) del ATR
//  Determina threshold y trailing activos
//+------------------------------------------------------------------+
void ActualizarRegimen()
{
   int hATR = iATR(GoldSymbol, PERIOD_M1, ATR_Period);
   if(hATR == INVALID_HANDLE) return;

   // Obtener ATR actual (barra 1, cerrada)
   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(hATR, 0, 1, 1, atrBuf) <= 0) {
      IndicatorRelease(hATR);
      return;
   }
   double atrActual = atrBuf[0];

   // Obtener las últimas ATR_SMA_Period barras de ATR para calcular SMA
   double atrHistory[];
   ArraySetAsSeries(atrHistory, true);
   if(CopyBuffer(hATR, 0, 1, ATR_SMA_Period, atrHistory) < ATR_SMA_Period) {
      IndicatorRelease(hATR);
      return;
   }
   IndicatorRelease(hATR);

   // Calcular SMA del ATR
   double suma = 0;
   for(int i = 0; i < ATR_SMA_Period; i++) {
      suma += atrHistory[i];
   }
   double atrSMA = suma / ATR_SMA_Period;

   if(atrSMA <= 0) return;

   // Calcular ratio
   regimenRatio = atrActual / atrSMA;

   // Determinar régimen y parámetros activos
   string regimenAnterior = regimenActual;

   if(regimenRatio >= Regimen_Turbo) {
      regimenActual   = "TURBO";
      thresholdActivo = Threshold_Turbo;
      trailPctActivo  = Trail_Turbo;
   } else if(regimenRatio <= Regimen_Siesta) {
      regimenActual   = "SIESTA";
      thresholdActivo = Threshold_Siesta;
      trailPctActivo  = Trail_Siesta;
   } else {
      regimenActual   = "NORMAL";
      thresholdActivo = Threshold_Normal;
      trailPctActivo  = Trail_Normal;
   }

   // Notificar cambio de régimen
   if(regimenActual != regimenAnterior && regimenAnterior != "") {
      string msg = "TURBO REGIMEN: " + regimenAnterior + " → " + regimenActual + "\n"
                 + "ATR ratio: " + DoubleToString(regimenRatio, 2) + "\n"
                 + "Threshold: " + DoubleToString(thresholdActivo, 1) + "x | Trail: " + DoubleToString(trailPctActivo, 0) + "%";
      Print("TURBO: ", msg);
      EnviarTelegram(msg);
   }
}

//+------------------------------------------------------------------+
//  DETECTOR: usa threshold adaptativo según régimen
//+------------------------------------------------------------------+
bool DetectarSniperSignal(string &direccion, double &ratio, double &atrVal)
{
   int hATR = iATR(GoldSymbol, PERIOD_M1, ATR_Period);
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
   if(CopyRates(GoldSymbol, PERIOD_M1, 1, 1, rates) < 1) return false;

   if(rates[0].time <= lastBarTime) return false;

   double body = MathAbs(rates[0].close - rates[0].open);
   ratio = body / atrVal;

   // ── TURBO: usa threshold adaptativo en lugar de fijo ──
   if(ratio >= thresholdActivo) {
      lastBarTime = rates[0].time;
      direccion = (rates[0].close > rates[0].open) ? "BUY" : "SELL";
      return true;
   }

   return false;
}

//+------------------------------------------------------------------+
//  MOMENTUM: evalúa si las últimas N barras siguen en dirección
//+------------------------------------------------------------------+
bool EvaluarMomentum(bool esBuy)
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   // Barras 1 a MomentumBars (cerradas)
   if(CopyRates(GoldSymbol, PERIOD_M1, 1, MomentumBars, rates) < MomentumBars)
      return false;

   for(int i = 0; i < MomentumBars; i++) {
      bool esVerde = rates[i].close > rates[i].open;
      if(esBuy && !esVerde)  return false;   // BUY necesita todas verdes
      if(!esBuy && esVerde)  return false;   // SELL necesita todas rojas
   }

   return true;
}

//+------------------------------------------------------------------+
void BuscarEntrada()
{
   datetime now = TimeCurrent();

   if(now - ultimoTradeTime < CooldownMinutes * 60) return;

   string direccion = "";
   double ratio = 0;
   double atrVal = 0;

   if(!DetectarSniperSignal(direccion, ratio, atrVal)) return;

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
   req.tp           = 0;
   req.deviation    = 20;
   req.magic        = MagicNumber;
   req.comment      = "SniperMind Turbo";
   req.type_filling = ORDER_FILLING_IOC;

   if(OrderSend(req, res)) {
      ultimoTradeTime  = now;
      trailPico        = 0;
      trailActivo      = false;
      barsEnTrade      = 0;
      lastTrailBarTime = 0;
      momentumActivo   = false;
      tradeDireccion   = direccion;
      ultimaDireccion  = direccion;

      string msg = "SNIPERMIND TURBO ENTRADA\n"
                 + (esBuy ? "COMPRA" : "VENTA") + " @ " + DoubleToString(precio, 2) + "\n"
                 + "Body/ATR: " + DoubleToString(ratio, 1) + "x (umbral " + regimenActual + ": " + DoubleToString(thresholdActivo, 1) + "x)\n"
                 + "ATR(14): " + DoubleToString(atrVal, 2) + " | Régimen: " + regimenActual + " (" + DoubleToString(regimenRatio, 2) + ")\n"
                 + "Trail: " + DoubleToString(trailPctActivo, 0) + "% | Min hold: " + IntegerToString(MinHoldBars) + " barras\n"
                 + "SL broker: $" + DoubleToString(StopLoss_Points, 0) + " pts";
      Print("TURBO: ", msg);
      EnviarTelegram(msg);
   } else {
      Print("TURBO ERROR al abrir: ", res.retcode, " - ", res.comment);
      EnviarTelegram("TURBO Error al abrir: " + IntegerToString(res.retcode));
   }
}

//+------------------------------------------------------------------+
//  TRAILING ADAPTATIVO: régimen + momentum boost
//  Precio vivo (heredado de v1.1)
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

      // ── Precio VIVO (heredado de v1.1) ──
      double precioVivo = SymbolInfoDouble(GoldSymbol, esBuy ? SYMBOL_BID : SYMBOL_ASK);
      double ganActual  = esBuy ? (precioVivo - entrada) : (entrada - precioVivo);

      if(ganActual > trailPico) {
         trailPico = ganActual;
      }

      // ── Contar barras M1 ──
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

      // ── MOMENTUM CHECK: ¿las últimas 3 barras siguen en dirección? ──
      bool momentumPrevio = momentumActivo;
      momentumActivo = EvaluarMomentum(esBuy);

      // Determinar trailing % efectivo
      double trailEfectivo = trailPctActivo;  // base del régimen
      if(momentumActivo) {
         trailEfectivo = Trail_Momentum;      // boost por momentum
      }

      // Notificar cambio de momentum (solo una vez)
      if(momentumActivo && !momentumPrevio) {
         Print("TURBO: Momentum detectado — trail boost a ", DoubleToString(Trail_Momentum, 0), "%");
      }

      // ── Evaluar trailing con % adaptativo ──
      double nivelCierre = trailPico * (1.0 - trailEfectivo / 100.0);

      if(ganActual <= nivelCierre) {
         string modoTrail = momentumActivo ? "MOMENTUM" : regimenActual;
         string motivo = "TRAIL " + DoubleToString(ganActual, 2) + " pts"
                       + " (pico: " + DoubleToString(trailPico, 2) + ")"
                       + " | " + IntegerToString(barsEnTrade) + " barras"
                       + " | modo: " + modoTrail + " (" + DoubleToString(trailEfectivo, 0) + "%)";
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
      string msg = "SNIPERMIND TURBO " + resultado + "\n"
                 + motivo + "\n"
                 + "PnL: $" + DoubleToString(pnl, 2) + "\n"
                 + "Régimen: " + regimenActual + " (" + DoubleToString(regimenRatio, 2) + ")";
      Print("TURBO CIERRE: ", msg);
      EnviarTelegram(msg);

      trailPico        = 0;
      trailActivo      = false;
      barsEnTrade      = 0;
      lastTrailBarTime = 0;
      momentumActivo   = false;
      tradeDireccion   = "";
   } else {
      Print("TURBO ERROR al cerrar: ", res.retcode);
      EnviarTelegram("TURBO Error al cerrar: " + IntegerToString(res.retcode));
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
//  DASHBOARD JSON — con datos de régimen Turbo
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
   json += "    \"version\": \"turbo_1.2\",\n";
   json += "    \"signal\": " + (smSignal ? "true" : "false") + ",\n";
   json += "    \"direction\": \"" + smDir + "\",\n";
   json += "    \"body_atr_ratio\": " + DoubleToString(smRatio, 2) + ",\n";
   json += "    \"atr_m1\": " + DoubleToString(smATR, 4) + ",\n";
   json += "    \"in_trade\": " + (HayOperacionBot() ? "true" : "false") + ",\n";
   json += "    \"trail_active\": " + (trailActivo ? "true" : "false") + ",\n";
   json += "    \"trail_peak\": " + DoubleToString(trailPico, 2) + ",\n";
   json += "    \"bars_in_trade\": " + IntegerToString(barsEnTrade) + ",\n";
   json += "    \"regime\": \"" + regimenActual + "\",\n";
   json += "    \"regime_ratio\": " + DoubleToString(regimenRatio, 2) + ",\n";
   json += "    \"threshold_active\": " + DoubleToString(thresholdActivo, 1) + ",\n";
   json += "    \"trail_pct_active\": " + DoubleToString(trailPctActivo, 0) + ",\n";
   json += "    \"momentum\": " + (momentumActivo ? "true" : "false") + "\n";
   json += "  }\n";
   json += "}";

   string filepath = OutputFolder + "\\" + filename + ".json";
   int fh = FileOpen(filepath, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(fh == INVALID_HANDLE) { Print("ERROR escribiendo ", filepath, ": ", GetLastError()); return; }
   FileWriteString(fh, json);
   FileClose(fh);
}
//+------------------------------------------------------------------+
