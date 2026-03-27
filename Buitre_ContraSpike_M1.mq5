//+------------------------------------------------------------------+
//|  Buitre_ContraSpike_M1.mq5                                      |
//|  v1.0 BUITRE — Contra-Spike: espera al rey, ataca en reversa    |
//|  1 trade/dia | Trail 3 fases | SL $20 | CRISPR filter ON        |
//|  El buitre: paciente, espera que el spike se agote, come restos  |
//+------------------------------------------------------------------+
#property copyright "SniperMind v1.0 BUITRE — Contra-Spike"
#property version   "1.0"
#property strict

// ── DASHBOARD ──
input string OutputFolder        = "ScalpingData_B";  // Carpeta propia
input int    RefreshSeconds      = 15;
input string GoldSymbol          = "GOLD#";

// ── BUITRE PARAMS ──
input bool   BotActivo           = true;
input double LotSize             = 0.05;              // 0.05 lot = $5/punto
input int    ATR_Period          = 14;
input double MinKingBody         = 15.0;              // Spike mínimo $15 para ser rey
input double StopLoss_Points     = 20.0;              // SL fijo $20
input double MaxSpread_Points    = 10.0;
input int    MinCoolingBars      = 3;                 // Esperar min 3 bars después del king
input int    MaxCoolingBars      = 30;                // No entrar si pasaron >30 bars
input int    MaxTradesPerDay     = 1;                 // UNA BALA AL DIA

// ── CRISPR FILTER ──
input bool   UseCRISPR           = true;              // Filtro king_vs_atr < MaxKingATR
input double MaxKingATR          = 8.3;               // CRISPR: no operar si king > 8.3x ATR

// ── CHAOS FILTER (MULTIPLEX) ──
input bool   UseChaosFilter      = true;              // Filtro de régimen de caos
input int    MaxSpikesBeforeKing = 8;                 // Max spikes >$15 antes del king

// ── TRAILING 3 FASES ──
// Fase 1 (0-9 bars): trail 25% del pico — dale espacio para respirar
// Fase 2 (10-24 bars): trail 15% — ya confirmó dirección
// Fase 3 (25+ bars): trail 8% — aprieta, protege ganancias
input double TrailPhase1_Pct     = 25.0;              // Bars 0-9
input double TrailPhase2_Pct     = 15.0;              // Bars 10-24
input double TrailPhase3_Pct     = 8.0;               // Bars 25+
input int    MinHoldBars         = 3;                 // Min bars antes de activar trail
input double MinPicoForTrail     = 3.0;               // Pico mínimo $3 para activar trail

// ── BREAK-EVEN ──
input bool   UsarBreakEven       = true;
input double BE_Trigger_Points   = 8.0;
input double BE_Offset_Points    = 2.0;

// ── P0 RISK GUARDRAILS ──
input double MaxDailyLoss        = 50.0;
input int    MaxConsecLosses     = 1;
input int    ConsecLossPauseMin  = 1440;              // 24hrs
input int    MaxTradeDurationMin = 120;               // 2 horas max (reversa tarda más)

input bool   CierreViernes       = true;
input int    MagicNumber         = 77774;             // Único para Buitre

// ── TELEGRAM ──
input string TelegramToken  = "8300562529:AAFvggt781mCuVHeF6Cu6lc7GDTaDGGbPWw";
input string TelegramChatID = "-1003743376076";

// ── Handles ──
int hATR_M1 = INVALID_HANDLE;

// ── Estado del bot ──
datetime ultimoTradeTime  = 0;
int      barsEnTrade      = 0;
double   trailPico        = 0;
bool     trailActivo      = false;
datetime lastBarTime      = 0;
datetime lastTrailBarTime = 0;

// ── BREAK-EVEN ──
bool     breakEvenActivo  = false;

// ── P0 RISK STATE ──
double   dailyPnL         = 0;
datetime dailyResetDate   = 0;
bool     dailyLimitHit    = false;
int      consecLosses     = 0;
datetime consecPauseUntil = 0;

// ── BUITRE: Estado del día ──
int      tradesToday       = 0;
double   kingBody          = 0;        // Body del spike rey actual
int      kingDir           = 0;        // 1=bull, -1=bear
datetime kingTime          = 0;        // Cuándo ocurrió el king
int      kingBarIndex      = 0;        // Índice de barra del king
double   kingATR           = 0;        // ATR al momento del king
int      spikeCountToday   = 0;        // Spikes >MinKingBody acumulados hoy
int      barsSinceKing     = 0;        // Bars desde el king
bool     kingTradeAttempted = false;   // Ya intentamos operar este king
datetime currentDayDate    = 0;        // Para reset diario

// ── P3: RESUMEN DIARIO ──
int      dailyTrades       = 0;
int      dailyWins         = 0;
double   dailyBestTrade    = 0;
double   dailyWorstTrade   = 0;

// ── PANEL ──
string panelPrefix = "BT_PANEL_";

// ── TELEGRAM QUEUE ──
string tgQueue[];
int    tgQueueCount = 0;

//+------------------------------------------------------------------+
int OnInit()
{
   hATR_M1 = iATR(GoldSymbol, PERIOD_M1, ATR_Period);

   string initMsg = "\xF0\x9F\xA6\x85 BUITRE CONTRA-SPIKE v1.0 ACTIVADO\n"
                   + "King min: $" + DoubleToString(MinKingBody, 0) + " | SL: $" + DoubleToString(StopLoss_Points, 0) + "\n"
                   + "Trail 3 fases: " + DoubleToString(TrailPhase1_Pct, 0) + "% > " + DoubleToString(TrailPhase2_Pct, 0) + "% > " + DoubleToString(TrailPhase3_Pct, 0) + "%\n"
                   + "CRISPR: " + (UseCRISPR ? "ON (max " + DoubleToString(MaxKingATR, 1) + "x)" : "OFF") + "\n"
                   + "Chaos: " + (UseChaosFilter ? "ON (max " + IntegerToString(MaxSpikesBeforeKing) + " spikes)" : "OFF") + "\n"
                   + "Lote: " + DoubleToString(LotSize, 2);
   Print(initMsg);

   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   CleanupPanel();
   if(hATR_M1 != INVALID_HANDLE) IndicatorRelease(hATR_M1);
}

//+------------------------------------------------------------------+
void OnTick()
{
   datetime now = TimeCurrent();

   // Dashboard + Panel
   static datetime lastUpdate = 0;
   if(now - lastUpdate >= RefreshSeconds) {
      lastUpdate = now;
      DrawPanel();
      FlushTelegramQueue();
   }

   if(!BotActivo) return;

   // ── RESET DIARIO ──
   MqlDateTime dtNow;
   TimeToStruct(now, dtNow);
   datetime hoy = StringToTime(IntegerToString(dtNow.year) + "." + IntegerToString(dtNow.mon) + "." + IntegerToString(dtNow.day));

   if(hoy != dailyResetDate) {
      // Resumen del día anterior
      if(dailyResetDate > 0 && dailyTrades > 0) {
         double winRate = (dailyTrades > 0) ? (dailyWins * 100.0 / dailyTrades) : 0;
         string resumen = "\xF0\x9F\x93\x8A BUITRE RESUMEN DIARIO\n"
            + "Trades: " + IntegerToString(dailyTrades) + " | Win: " + DoubleToString(winRate, 0) + "%\n"
            + "P&L: $" + DoubleToString(dailyPnL, 2) + "\n"
            + "Balance: $" + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2);
         EnviarTelegram(resumen);
      }

      // Reset todo
      dailyResetDate   = hoy;
      dailyPnL         = 0;
      dailyLimitHit    = false;
      consecLosses     = 0;
      dailyTrades      = 0;
      dailyWins        = 0;
      dailyBestTrade   = 0;
      dailyWorstTrade  = 0;
      tradesToday      = 0;

      // Reset estado Buitre
      kingBody         = 0;
      kingDir          = 0;
      kingTime         = 0;
      kingBarIndex     = 0;
      kingATR          = 0;
      spikeCountToday  = 0;
      barsSinceKing    = 0;
      kingTradeAttempted = false;
      currentDayDate   = hoy;

      Print("BUITRE: Reset diario. Escaneando spikes...");
   }

   // ── P0: CHECK LÍMITE DIARIO ──
   if(dailyLimitHit) {
      if(HayOperacionBot()) GestionarTrailing();
      return;
   }

   // ── CHECK 1 BALA AL DIA ──
   if(tradesToday >= MaxTradesPerDay && !HayOperacionBot()) return;

   // ── P0: CHECK PAUSA POR PÉRDIDAS CONSECUTIVAS ──
   if(now < consecPauseUntil) {
      if(HayOperacionBot()) GestionarTrailing();
      return;
   }

   // ── Cierre viernes ──
   if(CierreViernes && dtNow.day_of_week == 5 && dtNow.hour >= 20) {
      CerrarTodasLasOperaciones("CIERRE VIERNES");
      return;
   }

   // ── BUITRE: Escanear spikes y gestionar ──
   if(HayOperacionBot()) {
      GestionarTrailing();
   } else {
      EscanearSpikes();
      EvaluarEntrada();
   }
}

//+------------------------------------------------------------------+
//  BUITRE CORE: Escanear vela actual buscando spikes
//  Actualiza el "spike king" si aparece uno más grande
//+------------------------------------------------------------------+
void EscanearSpikes()
{
   // Leer vela cerrada más reciente (barra 1)
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   if(CopyRates(GoldSymbol, PERIOD_M1, 1, 1, rates) < 1) return;

   // Evitar procesar la misma barra dos veces
   if(rates[0].time <= lastBarTime) return;
   lastBarTime = rates[0].time;

   double body = MathAbs(rates[0].close - rates[0].open);
   int    dir  = (rates[0].close > rates[0].open) ? 1 : -1;

   // Incrementar bars since king
   if(kingBody > 0) barsSinceKing++;

   // ¿Es un spike significativo?
   if(body >= MinKingBody) {
      spikeCountToday++;

      // ¿Es el nuevo rey del día?
      if(body > kingBody) {
         // Obtener ATR actual
         double atrVal = 0;
         if(hATR_M1 != INVALID_HANDLE) {
            double atrBuf[];
            ArraySetAsSeries(atrBuf, true);
            if(CopyBuffer(hATR_M1, 0, 1, 1, atrBuf) > 0)
               atrVal = atrBuf[0];
         }

         // Nuevo king
         double oldKing = kingBody;
         kingBody      = body;
         kingDir       = dir;
         kingTime      = rates[0].time;
         kingATR       = (atrVal > 0) ? atrVal : 4.0;
         barsSinceKing = 0;
         kingTradeAttempted = false;  // Nuevo king = nueva oportunidad

         string dirStr = (dir > 0) ? "BULL" : "BEAR";
         string msg = "\xF0\x9F\x91\x91 BUITRE: Nuevo Spike King!\n"
                    + dirStr + " $" + DoubleToString(body, 2) + " @ " + TimeToString(kingTime, TIME_MINUTES) + "\n"
                    + "vs ATR: " + DoubleToString(body / kingATR, 1) + "x\n"
                    + "Spikes hoy: " + IntegerToString(spikeCountToday);
         if(oldKing > 0) msg += "\n(Destrona al anterior: $" + DoubleToString(oldKing, 1) + ")";
         Print("BUITRE: ", msg);
         EnviarTelegramDiferido(msg);
      }
   }
}

//+------------------------------------------------------------------+
//  BUITRE: Evaluar si es momento de entrar CONTRA el spike king
//+------------------------------------------------------------------+
void EvaluarEntrada()
{
   // Necesitamos un king
   if(kingBody < MinKingBody) return;

   // Ya operamos este king
   if(kingTradeAttempted) return;

   // Ya disparamos la bala
   if(tradesToday >= MaxTradesPerDay) return;

   // Cooling: esperar entre MinCoolingBars y MaxCoolingBars
   if(barsSinceKing < MinCoolingBars) return;
   if(barsSinceKing > MaxCoolingBars) {
      // Demasiado tarde para este king, marcarlo como intentado
      kingTradeAttempted = true;
      Print("BUITRE: King expirado — ", barsSinceKing, " bars (max ", MaxCoolingBars, ")");
      return;
   }

   // ── CRISPR FILTER: king_vs_atr < MaxKingATR ──
   double kingVsATR = (kingATR > 0) ? kingBody / kingATR : 999;
   if(UseCRISPR && kingVsATR >= MaxKingATR) {
      kingTradeAttempted = true;
      string crisprMsg = "\xF0\x9F\xA7\xAC BUITRE CRISPR FILTRO: king_vs_atr " + DoubleToString(kingVsATR, 1) + "x >= " + DoubleToString(MaxKingATR, 1) + "x\n"
                       + "Spike $" + DoubleToString(kingBody, 1) + " demasiado extremo — NO operar";
      Print("BUITRE: ", crisprMsg);
      EnviarTelegramDiferido(crisprMsg);
      return;
   }

   // ── CHAOS FILTER: spike_count_before < MaxSpikesBeforeKing ──
   if(UseChaosFilter && spikeCountToday > MaxSpikesBeforeKing) {
      kingTradeAttempted = true;
      string chaosMsg = "\xF0\x9F\x8C\x80 BUITRE CHAOS FILTER: " + IntegerToString(spikeCountToday) + " spikes > max " + IntegerToString(MaxSpikesBeforeKing) + "\n"
                      + "Dia de panico — NO operar";
      Print("BUITRE: ", chaosMsg);
      EnviarTelegramDiferido(chaosMsg);
      return;
   }

   // ── FILTRO DE SPREAD ──
   double ask = SymbolInfoDouble(GoldSymbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(GoldSymbol, SYMBOL_BID);
   double spread = ask - bid;
   if(spread > MaxSpread_Points) {
      Print("BUITRE SKIP: Spread $", DoubleToString(spread, 1), " > max $", DoubleToString(MaxSpread_Points, 1));
      return;
   }

   // ── ABRIR OPERACIÓN: CONTRA el king ──
   // King fue BULL → entramos SHORT (el spike sube, apostamos a que baja)
   // King fue BEAR → entramos LONG (el spike baja, apostamos a que sube)
   bool esBuy = (kingDir < 0);  // CONTRA el king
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
   req.tp           = 0;            // Sin TP — trailing en código
   req.deviation    = 20;
   req.magic        = MagicNumber;
   req.comment      = "Buitre v1.0";
   req.type_filling = ORDER_FILLING_IOC;

   if(OrderSend(req, res)) {
      ultimoTradeTime    = TimeCurrent();
      trailPico          = 0;
      trailActivo        = false;
      breakEvenActivo    = false;
      barsEnTrade        = 0;
      lastTrailBarTime   = 0;
      tradesToday++;
      kingTradeAttempted = true;

      string dirStr = esBuy ? "COMPRA (contra bear)" : "VENTA (contra bull)";
      string msg = "\xF0\x9F\xA6\x85 BUITRE " + dirStr + " @ $" + DoubleToString(precio, 2) + "\n"
                 + "Spike King: $" + DoubleToString(kingBody, 1) + " " + (kingDir > 0 ? "BULL" : "BEAR")
                 + " @ " + TimeToString(kingTime, TIME_MINUTES) + "\n"
                 + "Cooling: " + IntegerToString(barsSinceKing) + " bars\n"
                 + "vs ATR: " + DoubleToString(kingVsATR, 1) + "x | SL: $" + DoubleToString(StopLoss_Points, 0) + "\n"
                 + "Trail: 3 fases (" + DoubleToString(TrailPhase1_Pct, 0) + "/" + DoubleToString(TrailPhase2_Pct, 0) + "/" + DoubleToString(TrailPhase3_Pct, 0) + "%)\n"
                 + "Lote: " + DoubleToString(LotSize, 2) + " | Bala 1/1";
      Print("BUITRE: ", msg);
      EnviarTelegram(msg);
      LogTrade("ENTRADA", esBuy ? "BUY" : "SELL", precio, kingVsATR, "CONTRA_SPIKE", 0, 0, 0);
   } else {
      Print("BUITRE ERROR al abrir: ", res.retcode, " - ", res.comment);
      EnviarTelegram("\xF0\x9F\xA6\x85 BUITRE Error: " + IntegerToString(res.retcode));
   }
}

//+------------------------------------------------------------------+
//  TRAILING 3 FASES: 25% → 15% → 8% según edad del trade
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

      // ── DURACIÓN MÁXIMA ──
      if(MaxTradeDurationMin > 0) {
         datetime openTime = (datetime)PositionGetInteger(POSITION_TIME);
         int minOpen = (int)((TimeCurrent() - openTime) / 60);
         if(minOpen >= MaxTradeDurationMin) {
            string durMsg = "\xE2\x8F\xB0 BUITRE CIERRE POR TIEMPO — " + IntegerToString(minOpen) + " min\n"
               + "P&L: $" + DoubleToString(pnlActual, 2);
            Print("BUITRE: ", durMsg);
            CerrarOperacion(ticket, "TIEMPO MAX (" + IntegerToString(MaxTradeDurationMin) + " min)", pnlActual);
            return;
         }
      }

      // ── Precio VIVO ──
      double precioVivo = SymbolInfoDouble(GoldSymbol, esBuy ? SYMBOL_BID : SYMBOL_ASK);
      double ganActual  = esBuy ? (precioVivo - entrada) : (entrada - precioVivo);

      // Actualizar pico
      if(ganActual > trailPico) trailPico = ganActual;

      // ── BREAK-EVEN ──
      if(UsarBreakEven && !breakEvenActivo && ganActual >= BE_Trigger_Points) {
         double slNuevo = esBuy ? (entrada + BE_Offset_Points) : (entrada - BE_Offset_Points);
         double slActual = PositionGetDouble(POSITION_SL);
         bool moverSL = esBuy ? (slNuevo > slActual || slActual == 0) : (slNuevo < slActual || slActual == 0);

         if(moverSL) {
            MqlTradeRequest beReq = {};
            MqlTradeResult  beRes = {};
            beReq.action   = TRADE_ACTION_SLTP;
            beReq.position = ticket;
            beReq.symbol   = GoldSymbol;
            beReq.sl       = NormalizeDouble(slNuevo, (int)SymbolInfoInteger(GoldSymbol, SYMBOL_DIGITS));
            beReq.tp       = PositionGetDouble(POSITION_TP);

            if(OrderSend(beReq, beRes)) {
               breakEvenActivo = true;
               string beMsg = "\xF0\x9F\x9B\xA1 BUITRE Break-Even activado\n"
                  + "Nuevo SL: $" + DoubleToString(slNuevo, 2) + " | Gan: " + DoubleToString(ganActual, 2) + " pts";
               Print("BUITRE: ", beMsg);
               EnviarTelegramDiferido(beMsg);
            }
         }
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

      // ── Activar trailing ──
      if(barsEnTrade >= MinHoldBars && trailPico >= MinPicoForTrail) {
         trailActivo = true;
      }

      if(!trailActivo) return;

      // ── TRAILING 3 FASES ──
      double trailPct;
      if(barsEnTrade < 10) {
         trailPct = TrailPhase1_Pct;       // Fase 1: amplio
      } else if(barsEnTrade < 25) {
         trailPct = TrailPhase2_Pct;       // Fase 2: medio
      } else {
         trailPct = TrailPhase3_Pct;       // Fase 3: apretado
      }

      double nivelCierre = trailPico * (1.0 - trailPct / 100.0);

      if(ganActual <= nivelCierre) {
         int fase = (barsEnTrade < 10) ? 1 : (barsEnTrade < 25 ? 2 : 3);
         string motivo = "TRAIL F" + IntegerToString(fase) + " " + DoubleToString(ganActual, 2) + " pts"
                       + " (pico: " + DoubleToString(trailPico, 2) + ", " + DoubleToString(trailPct, 0) + "%)"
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
   PositionSelectByTicket(ticket);
   long tipo = PositionGetInteger(POSITION_TYPE);
   double precio = SymbolInfoDouble(GoldSymbol, tipo == POSITION_TYPE_BUY ? SYMBOL_BID : SYMBOL_ASK);

   MqlTradeRequest req = {};
   MqlTradeResult  res = {};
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
      string dirTrade = (tipo == POSITION_TYPE_BUY) ? "LONG" : "SHORT";
      string emoji = (pnl > 0) ? "\xF0\x9F\x92\xB0" : "\xF0\x9F\x94\xBB";
      string signo = (pnl > 0) ? "+" : "";
      string msg = emoji + " BUITRE " + signo + "$" + DoubleToString(pnl, 2) + " | " + dirTrade + "\n" + motivo;
      Print("BUITRE CIERRE: ", msg);
      EnviarTelegram(msg);
      LogTrade("CIERRE", dirTrade, precio, 0, "CONTRA_SPIKE", 0, pnl, barsEnTrade);

      // Reset trade state
      trailPico        = 0;
      trailActivo      = false;
      breakEvenActivo  = false;
      barsEnTrade      = 0;
      lastTrailBarTime = 0;

      // ── P3: TRACKING ──
      dailyTrades++;
      if(pnl > 0) dailyWins++;
      if(pnl > dailyBestTrade) dailyBestTrade = pnl;
      if(pnl < dailyWorstTrade) dailyWorstTrade = pnl;

      // ── P0: RISK ──
      dailyPnL += pnl;
      if(pnl < 0) {
         consecLosses++;
         if(consecLosses >= MaxConsecLosses) {
            consecPauseUntil = TimeCurrent() + ConsecLossPauseMin * 60;
            string pauseMsg = "\xE2\x9B\x94 BUITRE PAUSADO — " + IntegerToString(consecLosses) + " loss\n"
               + "Pausa " + IntegerToString(ConsecLossPauseMin) + " min\n"
               + "P&L hoy: $" + DoubleToString(dailyPnL, 2);
            Print("BUITRE: ", pauseMsg);
            EnviarTelegram(pauseMsg);
         }
      } else if(pnl > 0) {
         consecLosses = 0;
      }

      if(MathAbs(dailyPnL) >= MaxDailyLoss && dailyPnL < 0) {
         dailyLimitHit = true;
         string limitMsg = "\xF0\x9F\x9A\xA8 BUITRE LIMITE DIARIO\n"
            + "P\xC3\xA9rdida: $" + DoubleToString(dailyPnL, 2) + " >= -$" + DoubleToString(MaxDailyLoss, 2);
         Print("BUITRE: ", limitMsg);
         EnviarTelegram(limitMsg);
      }
   } else {
      Print("BUITRE ERROR cierre: ", res.retcode);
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
      CerrarOperacion(ticket, motivo, PositionGetDouble(POSITION_PROFIT));
   }
}

//+------------------------------------------------------------------+
//  TELEGRAM
//+------------------------------------------------------------------+
void EnviarTelegram(string mensaje)
{
   string url = "https://api.telegram.org/bot" + TelegramToken + "/sendMessage";
   string params = "chat_id=" + TelegramChatID + "&text=" + mensaje;
   char data[];
   char result[];
   string headers = "Content-Type: application/x-www-form-urlencoded\r\n";
   StringToCharArray(params, data, 0, StringLen(params));
   WebRequest("POST", url, headers, 1000, data, result, headers);
}

void EnviarTelegramDiferido(string mensaje)
{
   if(tgQueueCount < 10) {
      ArrayResize(tgQueue, tgQueueCount + 1);
      tgQueue[tgQueueCount] = mensaje;
      tgQueueCount++;
   }
}

void FlushTelegramQueue()
{
   if(tgQueueCount == 0) return;
   string batch = "";
   for(int i = 0; i < tgQueueCount; i++) {
      if(i > 0) batch += "\n---\n";
      batch += tgQueue[i];
   }
   EnviarTelegram(batch);
   tgQueueCount = 0;
   ArrayResize(tgQueue, 0);
}

//+------------------------------------------------------------------+
//  LOG CSV
//+------------------------------------------------------------------+
void LogTrade(string tipo, string direccion, double precio, double ratio,
              string regimen, double trail, double pnl, int barras)
{
   string filepath = OutputFolder + "\\trades_log.csv";
   bool existe = false;
   int fhCheck = FileOpen(filepath, FILE_READ | FILE_TXT | FILE_ANSI);
   if(fhCheck != INVALID_HANDLE) { existe = true; FileClose(fhCheck); }

   int fh = FileOpen(filepath, FILE_WRITE | FILE_READ | FILE_TXT | FILE_ANSI);
   if(fh == INVALID_HANDLE) return;
   if(!existe) FileWriteString(fh, "timestamp,tipo,direccion,precio,king_vs_atr,regimen,trail_pct,pnl,barras,magic\n");
   FileSeek(fh, 0, SEEK_END);

   string line = TimeToString(TimeCurrent(), TIME_DATE|TIME_MINUTES|TIME_SECONDS) + ","
               + tipo + "," + direccion + "," + DoubleToString(precio, 2) + ","
               + DoubleToString(ratio, 1) + "," + regimen + ","
               + DoubleToString(trail, 0) + "," + DoubleToString(pnl, 2) + ","
               + IntegerToString(barras) + "," + IntegerToString(MagicNumber) + "\n";
   FileWriteString(fh, line);
   FileClose(fh);
}

//+------------------------------------------------------------------+
//  PANEL VISUAL ON-CHART
//+------------------------------------------------------------------+
void PanelCreateLabel(string name, int x, int y, string text, color clr, int fontSize=9)
{
   string objName = panelPrefix + name;
   if(ObjectFind(0, objName) < 0) {
      ObjectCreate(0, objName, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, objName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, objName, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetString(0, objName, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, objName, OBJPROP_FONTSIZE, fontSize);
      ObjectSetInteger(0, objName, OBJPROP_SELECTABLE, false);
   }
   ObjectSetInteger(0, objName, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, objName, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, objName, OBJPROP_TEXT, text);
   ObjectSetInteger(0, objName, OBJPROP_COLOR, clr);
}

void PanelCreateBG(string name, int x, int y, int w, int h, color bgClr)
{
   string objName = panelPrefix + name;
   if(ObjectFind(0, objName) < 0) {
      ObjectCreate(0, objName, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, objName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, objName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, objName, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   }
   ObjectSetInteger(0, objName, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, objName, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, objName, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, objName, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, objName, OBJPROP_BGCOLOR, bgClr);
   ObjectSetInteger(0, objName, OBJPROP_COLOR, clrDarkSlateGray);
   ObjectSetInteger(0, objName, OBJPROP_BACK, false);
}

void DrawPanel()
{
   int px = 10, py = 30;
   int pw = 300, lineH = 16;

   PanelCreateBG("BG", px-5, py-5, pw, 320, C'15,15,25');
   PanelCreateBG("HEADER_BG", px-5, py-5, pw, 26, C'80,40,40');

   PanelCreateLabel("TITLE", px+2, py, "\xF0\x9F\xA6\x85 BUITRE CONTRA-SPIKE v1.0", clrOrange, 11);

   int y1 = py + 30;

   // ── SPIKE KING ──
   if(kingBody > 0) {
      string kDir = (kingDir > 0) ? "BULL" : "BEAR";
      color kClr = (kingDir > 0) ? clrLime : clrRed;
      double kRatio = (kingATR > 0) ? kingBody / kingATR : 0;
      PanelCreateLabel("KING", px+2, y1, "King: $" + DoubleToString(kingBody, 1) + " " + kDir + " (" + DoubleToString(kRatio, 1) + "x ATR)", kClr);
      y1 += lineH;
      PanelCreateLabel("KING_TIME", px+2, y1, "@ " + TimeToString(kingTime, TIME_MINUTES) + " | Cooling: " + IntegerToString(barsSinceKing) + " bars", clrSilver);
      y1 += lineH;
      PanelCreateLabel("SPIKES", px+2, y1, "Spikes hoy: " + IntegerToString(spikeCountToday), clrSilver);
   } else {
      PanelCreateLabel("KING", px+2, y1, "Esperando spike...", clrGray);
      y1 += lineH;
      PanelCreateLabel("KING_TIME", px+2, y1, "", C'15,15,25');
      y1 += lineH;
      PanelCreateLabel("SPIKES", px+2, y1, "Spikes hoy: 0", clrGray);
   }
   y1 += lineH + 4;

   PanelCreateBG("SEP1", px, y1, pw-12, 1, clrDarkSlateGray);
   y1 += 6;

   // ── FILTROS ──
   string crisprStr = UseCRISPR ? "ON (max " + DoubleToString(MaxKingATR, 1) + "x)" : "OFF";
   string chaosStr = UseChaosFilter ? "ON (max " + IntegerToString(MaxSpikesBeforeKing) + ")" : "OFF";
   PanelCreateLabel("CRISPR", px+2, y1, "CRISPR: " + crisprStr + " | Chaos: " + chaosStr, clrSilver);
   y1 += lineH;

   double spread = SymbolInfoDouble(GoldSymbol, SYMBOL_ASK) - SymbolInfoDouble(GoldSymbol, SYMBOL_BID);
   color spreadClr = spread > 5.0 ? clrRed : (spread > 3.0 ? clrYellow : clrLimeGreen);
   PanelCreateLabel("SPREAD", px+2, y1, "Spread: $" + DoubleToString(spread, 2), spreadClr);
   y1 += lineH + 4;

   PanelCreateBG("SEP2", px, y1, pw-12, 1, clrDarkSlateGray);
   y1 += 6;

   // ── TRADE ──
   bool enTrade = HayOperacionBot();
   if(enTrade) {
      for(int i = 0; i < PositionsTotal(); i++) {
         ulong ticket = PositionGetTicket(i);
         if(!PositionSelectByTicket(ticket)) continue;
         if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
         if(PositionGetString(POSITION_SYMBOL) != GoldSymbol) continue;

         double entrada = PositionGetDouble(POSITION_PRICE_OPEN);
         double pnl     = PositionGetDouble(POSITION_PROFIT);
         long   tipo    = PositionGetInteger(POSITION_TYPE);
         bool   esBuy   = (tipo == POSITION_TYPE_BUY);
         double precioVivo = SymbolInfoDouble(GoldSymbol, esBuy ? SYMBOL_BID : SYMBOL_ASK);
         double ganPts  = esBuy ? (precioVivo - entrada) : (entrada - precioVivo);

         color dirClr = esBuy ? clrLime : clrRed;
         PanelCreateLabel("TRADE_DIR", px+2, y1, "Trade: " + (esBuy ? "LONG" : "SHORT") + " @ $" + DoubleToString(entrada, 2), dirClr);
         y1 += lineH;

         color pnlClr = pnl >= 0 ? clrLime : clrRed;
         PanelCreateLabel("TRADE_PNL", px+2, y1, "P&L: $" + DoubleToString(pnl, 2) + " (" + DoubleToString(ganPts, 2) + " pts)", pnlClr);
         y1 += lineH;

         int fase = (barsEnTrade < 10) ? 1 : (barsEnTrade < 25 ? 2 : 3);
         double trPct = (fase == 1) ? TrailPhase1_Pct : (fase == 2 ? TrailPhase2_Pct : TrailPhase3_Pct);
         string trStr = trailActivo ? ("F" + IntegerToString(fase) + " " + DoubleToString(trPct, 0) + "% | Pico: " + DoubleToString(trailPico, 2))
                                    : ("Esperando " + IntegerToString(MinHoldBars - barsEnTrade) + " barras");
         PanelCreateLabel("TRADE_TRAIL", px+2, y1, "Trail: " + trStr, trailActivo ? clrGold : clrGray);
         y1 += lineH;

         PanelCreateLabel("TRADE_BARS", px+2, y1, "Barras: " + IntegerToString(barsEnTrade) + " | BE: " + (breakEvenActivo ? "SI" : "no"), clrSilver);
         y1 += lineH;
         break;
      }
   } else {
      string statusStr = (tradesToday >= MaxTradesPerDay) ? "Bala usada — esperando manana" : "Esperando king...";
      color statusClr = (tradesToday >= MaxTradesPerDay) ? clrYellow : clrLimeGreen;
      PanelCreateLabel("TRADE_DIR", px+2, y1, statusStr, statusClr);
      y1 += lineH;
      PanelCreateLabel("TRADE_PNL", px+2, y1, "", C'15,15,25');
      y1 += lineH;
      PanelCreateLabel("TRADE_TRAIL", px+2, y1, "", C'15,15,25');
      y1 += lineH;
      PanelCreateLabel("TRADE_BARS", px+2, y1, "", C'15,15,25');
      y1 += lineH;
   }
   y1 += 4;

   PanelCreateBG("SEP3", px, y1, pw-12, 1, clrDarkSlateGray);
   y1 += 6;

   // ── RISK ──
   color pnlDayClr = dailyPnL >= 0 ? clrLimeGreen : clrOrangeRed;
   string dayPnlStr = (dailyPnL >= 0 ? "+" : "") + "$" + DoubleToString(dailyPnL, 2);
   PanelCreateLabel("DAY_PNL", px+2, y1, "Hoy: " + dayPnlStr + " | Trades: " + IntegerToString(dailyTrades), pnlDayClr);
   y1 += lineH;

   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity  = AccountInfoDouble(ACCOUNT_EQUITY);
   color eqClr = equity >= balance ? clrLimeGreen : clrOrangeRed;
   PanelCreateLabel("BALANCE", px+2, y1, "Bal: $" + DoubleToString(balance, 2) + " | Eq: $" + DoubleToString(equity, 2), eqClr);
   y1 += lineH;

   PanelCreateLabel("CONFIG", px+2, y1, "SL: $" + DoubleToString(StopLoss_Points, 0) + " | Lot: " + DoubleToString(LotSize, 2) + " | Magic: " + IntegerToString(MagicNumber), clrDimGray);
   y1 += lineH;

   PanelCreateLabel("TIME", px+2, y1, TimeToString(TimeCurrent(), TIME_MINUTES|TIME_SECONDS), clrDimGray);

   ChartRedraw(0);
}

void CleanupPanel()
{
   int total = ObjectsTotal(0, 0, -1);
   for(int i = total - 1; i >= 0; i--) {
      string name = ObjectName(0, i, 0, -1);
      if(StringFind(name, panelPrefix) == 0) ObjectDelete(0, name);
   }
   ChartRedraw(0);
}
//+------------------------------------------------------------------+
