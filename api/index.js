// api/index.js — API REST & Serverless Handler pour Vercel & Node.js
// Plateforme Difonsé — Pièces Détachées, Paiement Direct & Retainer Plateforme (Sénégal)

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const url = require('url');
const voiceEngine = require('../assets/voice-engine.js');

// Supabase Server Configuration
const SUPABASE_URL = process.env.SUPABASE_URL || "https://qqhgxnizhxfqanswjpmg.supabase.co";
const SUPABASE_ANON_KEY = process.env.SUPABASE_ANON_KEY || "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InFxaGd4bml6aHhmcWFuc3dqcG1nIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUyOTAzMTAsImV4cCI6MjExMDg2NjMxMH0.PQ9qZ1HrSzq4u7EbOwa3PqTdY5Me9ECzx2MPIeylq-M";
const SUPABASE_PUBLISHABLE_KEY = process.env.SUPABASE_PUBLISHABLE_KEY || "sb_publishable_Ae2cpdJhhmU15DUD4-iiTA_BX09Wf-a";
const SUPABASE_SECRET_KEY = (process.env.SUPABASE_SECRET_KEY || "").trim();
const SUPABASE_JWKS_URL = process.env.SUPABASE_JWKS_URL || `${SUPABASE_URL}/auth/v1/.well-known/jwks.json`;

// N'accepte qu'une vraie clé serveur : une clé publique collée par erreur est ignorée.
function isServerKey(key) {
  if (key.startsWith('sb_secret_')) return true;
  try {
    return JSON.parse(Buffer.from(key.split('.')[1], 'base64').toString('utf8')).role === 'service_role';
  } catch (e) {
    return false;
  }
}
const USES_SERVER_KEY = isServerKey(SUPABASE_SECRET_KEY);

let supabaseServerClient = null;
try {
  const { createClient } = require('@supabase/supabase-js');
  supabaseServerClient = createClient(SUPABASE_URL, USES_SERVER_KEY ? SUPABASE_SECRET_KEY : SUPABASE_ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: false }
  });
} catch (e) {
  // Optional in environments where @supabase/supabase-js is not pre-installed
}

// Exécute une écriture Supabase et renvoie true si elle a réussi (supabase-js renvoie les erreurs sans les lever).
async function runWrite(label, query) {
  try {
    const { error } = await query;
    if (!error) return true;
    console.warn(`[Difonsé API] Écriture ${label} refusée :`, error.code, error.message);
  } catch (e) {
    console.warn(`[Difonsé API] Écriture ${label} impossible :`, e.message);
  }
  return false;
}

// Écritures secondaires (journal, profils) : attendues avant de répondre, car Vercel fige la fonction ensuite.
const pendingWrites = new Set();
function queueWrite(label, query) {
  const write = runWrite(label, query).finally(() => pendingWrites.delete(write));
  pendingWrites.add(write);
}
async function flushWrites() {
  if (pendingWrites.size === 0) return;
  let timer;
  await Promise.race([
    Promise.all([...pendingWrites]),
    new Promise(resolve => { timer = setTimeout(resolve, 4000); })
  ]);
  clearTimeout(timer);
}

// Chargement des données JSON avec fallback
function loadDataFile(filename, fallback = []) {
  try {
    const fullPath = path.join(process.cwd(), 'data', filename);
    if (fs.existsSync(fullPath)) {
      return JSON.parse(fs.readFileSync(fullPath, 'utf8'));
    }
  } catch (e) {
    console.warn(`[Difonsé API] Erreur lecture ${filename}:`, e.message);
  }
  return fallback;
}

// Sauvegarde facultative (compatible Serverless)
function saveDataFile(filename, data) {
  try {
    const fullPath = path.join(process.cwd(), 'data', filename);
    fs.writeFileSync(fullPath, JSON.stringify(data, null, 2), 'utf8');
  } catch (e) {
    // Les conteneurs Vercel peuvent être read-only en production
  }
}

// État en mémoire initialisé (zéro donnée fictive — Supabase est la source de vérité unique)
let products = loadDataFile('products.json', []);
let orders = loadDataFile('orders.json', []);
let users = loadDataFile('users.json', []);
let disputes = loadDataFile('disputes.json', []);
let payouts = loadDataFile('payouts.json', []);
let activities = loadDataFile('activities.json', []);
let localNotifications = loadDataFile('notifications.json', []);

function mapDbOrder(o) {
  return {
    id: o.id,
    productId: o.product_id,
    partName: o.part_name,
    clientFirstName: o.client_first_name,
    clientLastName: o.client_last_name,
    clientName: o.client_name,
    clientPhone: o.client_phone,
    deliveryAddress: o.delivery_address,
    deliveryNotes: o.delivery_notes,
    deliveryGps: o.delivery_gps,
    solvencyScore: o.solvency_score,
    solvencyStatus: o.solvency_status,
    vendorId: o.vendor_id,
    vendorName: o.vendor_name,
    vendorCode: o.vendor_code,
    vendorShopLocation: o.vendor_shop_location,
    vendorPhone: o.vendor_phone,
    provider: o.payment_provider || 'Wave',
    vendorBankPrice: Number(o.vendor_bank_price) || 0,
    vendorNetPrice: Number(o.vendor_net_price) || 0,
    commission: Number(o.commission) || 0,
    platformRetainer: Number(o.platform_retainer) || 0,
    totalPaid: Number(o.total_paid) || 0,
    pickupCode: o.pickup_code,
    step: Number(o.step) || 2,
    stepLabel: o.step_label,
    vendorPaymentStatus: o.vendor_payment_status,
    actionRequired: o.action_required,
    timeline: o.timeline,
    createdAt: o.created_at
  };
}

function mapDbProduct(p) {
  return {
    id: p.id,
    name: p.name,
    oem: p.oem,
    vehicle: p.vehicle,
    category: p.category,
    condition: p.condition,
    conditionLabel: p.condition_label,
    bankPrice: Number(p.bank_price) || 0,
    commission: Number(p.commission) || 0,
    publicPrice: Number(p.public_price) || 0,
    vendor: p.vendor,
    vendorId: p.vendor_id,
    vendorCode: p.vendor_code,
    vendorPhone: p.vendor_phone,
    hub: p.hub,
    stock: p.stock != null ? Number(p.stock) : 1,
    image: p.image || '',
    gallery: p.image ? [p.image] : [],
    compatibleCar: p.compatible_car || p.vehicle,
    partTermId: p.part_term_id || null,
    partTermCode: p.part_term_code || null,
    createdAt: p.created_at
  };
}

// Lectures « strict » : renvoient null si la base ne répond pas, au lieu des données en mémoire.
async function fetchOrdersFromSupabase(strict = false) {
  if (supabaseServerClient) {
    try {
      const { data, error } = await supabaseServerClient
        .from('orders')
        .select('*')
        .order('created_at', { ascending: false });
      if (!error && Array.isArray(data)) {
        orders = data.map(mapDbOrder);
        return orders;
      }
    } catch (e) {}
    if (strict) return null;
  }
  return [...orders].sort((a, b) => new Date(b.createdAt || b.created_at || 0) - new Date(a.createdAt || a.created_at || 0));
}

async function fetchOrderById(orderId) {
  if (!orderId) return null;
  if (supabaseServerClient) {
    try {
      const { data, error } = await supabaseServerClient.from('orders').select('*').eq('id', orderId).maybeSingle();
      if (!error && data) return mapDbOrder(data);
    } catch (e) {}
  }
  return orders.find(o => o.id === orderId) || null;
}

async function fetchProductsFromSupabase(strict = false) {
  if (supabaseServerClient) {
    try {
      const { data, error } = await supabaseServerClient
        .from('products')
        .select('*')
        .order('created_at', { ascending: false });
      if (!error && Array.isArray(data)) {
        products = data.map(mapDbProduct);
        return products;
      }
    } catch (e) {}
    if (strict) return null;
  }
  return products;
}

async function fetchActivitiesFromSupabase(section, strict = false) {
  if (supabaseServerClient) {
    try {
      let q = supabaseServerClient.from('activities').select('*').order('created_at', { ascending: false }).limit(120);
      if (section && section !== 'all') q = q.eq('section', section);
      const { data, error } = await q;
      if (!error && Array.isArray(data)) {
        return data.map(a => ({
          id: a.id,
          section: a.section,
          actor: a.actor,
          action: a.action,
          details: a.details,
          amount: Number(a.amount) || 0,
          icon: a.icon,
          timestamp: a.created_at
        }));
      }
    } catch (e) {}
    if (strict) return null;
  }
  if (section && section !== 'all') return activities.filter(a => a.section === section);
  return activities;
}

// Notifications bilatérales : Acheteur ET Vendeur reçoivent chaque événement de commande
async function notifyBothParties(order, eventType, extra = {}) {
  if (!order) return;
  const part = order.partName || 'Pièce Auto';
  const oid = order.id || '';
  const total = order.totalPaid || 0;
  const vNet = order.vendorNetPrice != null ? order.vendorNetPrice : (order.vendorBankPrice || 0);
  const reason = extra.reason || '';

  const templates = {
    ORDER_PLACED: {
      buyerSubject: `Commande ${oid} confirmée`,
      buyerMsg: `Votre commande ${oid} (${part} · ${total} FCFA) est confirmée. Livraison en préparation avec garantie 48H.`,
      sellerSubject: `Nouvelle vente ${oid} !`,
      sellerMsg: `Nouvelle commande payée ${oid} pour « ${part} » (${vNet} FCFA net). Code retrait coursier : ${order.pickupCode || 'PK-000'}.`
    },
    ORDER_ADVANCE: {
      buyerSubject: `Commande ${oid} en cours de livraison (Essai 48H)`,
      buyerMsg: `Votre pièce « ${part} » (${oid}) a été remise au coursier. Votre délai d'essai atelier 48H est activé.`,
      sellerSubject: `Remise coursier validée · ${oid}`,
      sellerMsg: `Remise confirmée au coursier pour ${oid} (« ${part} »). L'acheteur dispose de 48H d'essai conformité.`
    },
    ORDER_CONFIRMED: {
      buyerSubject: `Commande ${oid} validée conforme`,
      buyerMsg: `Merci ! La conformité de votre pièce « ${part} » (${oid}) est validée. Transaction clôturée.`,
      sellerSubject: `Transaction ${oid} clôturée conforme ✓`,
      sellerMsg: `L'acheteur a validé la conformité de « ${part} » (${oid}). Vente définitivement clôturée (${vNet} FCFA net).`
    },
    ORDER_RETURNED: {
      buyerSubject: `Retour & remboursement ${oid} exécuté`,
      buyerMsg: `Retour validé sous garantie 48H pour ${oid} (« ${part} »). Remboursement de ${total} FCFA déclenché via ${order.provider || 'Wave'}.${reason ? ' Motif : ' + reason : ''}`,
      sellerSubject: `Retour pièce sous garantie 48H · ${oid}`,
      sellerMsg: `La pièce « ${part} » (${oid}) est retournée sous garantie 48H par le coursier Tiak-Tiak.${reason ? ' Motif : ' + reason : ''}`
    },
    ORDER_CANCELLED: {
      buyerSubject: `Commande ${oid} annulée · Remboursement`,
      buyerMsg: `Votre commande ${oid} (« ${part} ») a été annulée${extra.cancelledBy === 'buyer' ? ' à votre demande' : ' par Difonsé'}. Remboursement intégral de ${total} FCFA via ${order.provider || 'Wave'}.${reason ? ' Motif : ' + reason : ''}`,
      sellerSubject: `Commande ${oid} annulée`,
      sellerMsg: `La commande ${oid} (« ${part} ») a été annulée${extra.cancelledBy === 'buyer' ? ' par l\'acheteur' : ' par l\'administration'}.${reason ? ' Motif : ' + reason : ''} Ne remettez pas la pièce au coursier.`
    }
  };

  const tpl = templates[eventType];
  if (!tpl) return;

  const nowIso = new Date().toISOString();
  const rows = [
    {
      order_id: oid,
      recipient_role: 'buyer',
      recipient_name: order.clientName || 'Acheteur',
      recipient_phone: order.clientPhone || '',
      recipient_email: extra.buyerEmail || order.clientEmail || '',
      vendor_code: null,
      channel: 'in_app_sms',
      subject: tpl.buyerSubject,
      message: tpl.buyerMsg,
      status: 'SENT',
      is_read: false,
      created_at: nowIso
    },
    {
      order_id: oid,
      recipient_role: 'seller',
      recipient_name: order.vendorName || 'Vendeur',
      recipient_phone: order.vendorPhone || '',
      recipient_email: '',
      vendor_code: order.vendorCode || null,
      channel: 'in_app_sms',
      subject: tpl.sellerSubject,
      message: tpl.sellerMsg,
      status: 'SENT',
      is_read: false,
      created_at: nowIso
    }
  ];

  localNotifications = [...rows, ...localNotifications].slice(0, 300);
  saveDataFile('notifications.json', localNotifications);

  if (supabaseServerClient) {
    try {
      await supabaseServerClient.from('notifications').insert(rows);
    } catch (e) {}
  }

  // Envoi email réel si RESEND_API_KEY configurée
  if (process.env.RESEND_API_KEY && rows[0].recipient_email) {
    try {
      await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: { 'Authorization': `Bearer ${process.env.RESEND_API_KEY}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          from: process.env.RESEND_FROM || 'Difonsé <commandes@difonse.sn>',
          to: [rows[0].recipient_email],
          subject: tpl.buyerSubject,
          text: tpl.buyerMsg
        })
      });
    } catch (e) {}
  }
}

// ----------------- MODULE RECHERCHE VOCALE & LEXIQUE (§2 - §7) -----------------
const ASR_MODE_DEFAULT = process.env.ASR_MODE || 'simulated';
const ASR_ENDPOINT = process.env.ASR_ENDPOINT || '';
const ASR_API_KEY = process.env.ASR_API_KEY || '';

let localLexiconCache = loadDataFile('lexicon.json', { partTerms: [], vehicleModels: [] });
let localVoiceSearches = loadDataFile('voice_searches.json', []);
let localVoiceDemands = loadDataFile('voice_demands.json', []);
let localVoiceSettings = loadDataFile('voice_settings.json', {
  id: 'default',
  threshold_high: 0.85,
  threshold_medium: 0.60,
  audio_retention_days: 90,
  asr_mode: ASR_MODE_DEFAULT
});

// Interface SpeechToTextProvider (§3) — Aucun modèle CC-BY-NC (Whosper-large-v2 Apache 2.0 / Whisper large-v3 MIT)
const SpeechToTextProvider = {
  async transcribe(audioBase64, options = {}) {
    const mode = (options.asrMode || process.env.ASR_MODE || 'simulated').toLowerCase();
    const hints = Array.isArray(options.hints) ? options.hints : [];

    // Mode démarrage / démo simulé (§3)
    if (mode === 'simulated' || !ASR_ENDPOINT) {
      const simText = String(options.simulatedText || '').trim();
      return {
        text: simText,
        language: 'wo-fr',
        confidence: simText ? 0.95 : 0,
        provider: mode === 'simulated' ? 'simulated' : `${mode}-fallback-simulated`
      };
    }

    // Mode Whosper-large-v2 (CAYTU Apache 2.0) ou Whisper large-v3 via endpoint HTTP OpenAI-compatible
    try {
      const modelName = mode === 'whosper'
        ? (process.env.ASR_MODEL || 'caytu/whosper-large-v2')
        : (process.env.ASR_MODEL || 'whisper-large-v3');
      const promptHints = hints.slice(0, 120).join(', ');

      // Décodage base64 -> Buffer
      const rawB64 = String(audioBase64 || '').replace(/^data:audio\/[a-z0-9.+-]+;base64,/i, '');
      const audioBuf = Buffer.from(rawB64, 'base64');
      const formData = new FormData();
      const mimeType = options.mimeType || 'audio/webm';
      const ext = mimeType.includes('mp4') || mimeType.includes('m4a') ? 'm4a' : (mimeType.includes('wav') ? 'wav' : 'webm');
      formData.append('file', new Blob([audioBuf], { type: mimeType }), `voice.${ext}`);
      formData.append('model', modelName);
      if (promptHints) formData.append('prompt', promptHints);

      const headers = {};
      if (ASR_API_KEY) headers['Authorization'] = `Bearer ${ASR_API_KEY}`;

      const resp = await fetch(ASR_ENDPOINT, {
        method: 'POST',
        headers,
        body: formData
      });
      if (!resp.ok) throw new Error(`ASR HTTP ${resp.status}`);
      const json = await resp.json();
      return {
        text: String(json.text || '').trim(),
        language: json.language || 'wo-fr',
        confidence: typeof json.confidence === 'number' ? json.confidence : 0.9,
        provider: modelName
      };
    } catch (err) {
      console.warn('[Difonsé ASR] Fallback sur texte simulé:', err.message);
      const fallbackText = String(options.simulatedText || '').trim();
      return {
        text: fallbackText,
        language: 'wo-fr',
        confidence: fallbackText ? 0.85 : 0,
        provider: `${mode}-error-fallback`
      };
    }
  }
};

async function loadLexiconDataset() {
  let partTerms = [];
  let vehicleModels = [];
  let settings = { ...localVoiceSettings };

  if (supabaseServerClient) {
    try {
      const [termsRes, varsRes, vehRes, setRes] = await Promise.all([
        supabaseServerClient.from('part_terms').select('*').order('code', { ascending: true }).limit(2000),
        supabaseServerClient.from('part_term_variants').select('*').order('hits', { ascending: false }).limit(5000),
        supabaseServerClient.from('vehicle_models').select('*').order('brand', { ascending: true }).limit(1000),
        supabaseServerClient.from('voice_settings').select('*').eq('id', 'default').maybeSingle()
      ]);

      if (!termsRes.error && Array.isArray(termsRes.data) && termsRes.data.length > 0) {
        const variantsByTerm = new Map();
        (varsRes.data || []).forEach(v => {
          const list = variantsByTerm.get(v.part_term_id) || [];
          list.push(v);
          variantsByTerm.set(v.part_term_id, list);
        });
        partTerms = termsRes.data.map(t => ({
          ...t,
          variants: variantsByTerm.get(t.id) || []
        }));
      }
      if (!vehRes.error && Array.isArray(vehRes.data) && vehRes.data.length > 0) {
        vehicleModels = vehRes.data;
      }
      if (!setRes.error && setRes.data) {
        settings = setRes.data;
        localVoiceSettings = settings;
      }
    } catch (e) {}
  }

  if (partTerms.length === 0 && Array.isArray(localLexiconCache.partTerms)) {
    partTerms = localLexiconCache.partTerms;
  }
  if (vehicleModels.length === 0 && Array.isArray(localLexiconCache.vehicleModels)) {
    vehicleModels = localLexiconCache.vehicleModels;
  }
  return { partTerms, vehicleModels, settings };
}

function buildAsrHints(partTerms, vehicleModels) {
  const hints = [];
  (partTerms || []).forEach(t => {
    if (t.is_active !== false && (t.canonical_name || t.canonicalName)) {
      hints.push(t.canonical_name || t.canonicalName);
    }
  });
  (vehicleModels || []).slice(0, 30).forEach(v => {
    if (v.brand && v.model) hints.push(`${v.brand} ${v.model}`);
  });
  return hints;
}

function logActivity(section, actor, action, details, amount = 0, icon = "info") {
  const item = {
    id: `act_${Date.now()}_${crypto.randomBytes(4).toString('hex')}`,
    section,
    actor,
    action,
    details,
    amount: Number(amount) || 0,
    icon,
    timestamp: new Date().toISOString()
  };
  activities.unshift(item);
  if (activities.length > 50) activities.pop();
  saveDataFile('activities.json', activities);

  if (supabaseServerClient) {
    queueWrite('activities', supabaseServerClient.from('activities').insert([{
      id: item.id,
      section: item.section || 'platform',
      actor: item.actor || 'Utilisateur',
      action: item.action || 'ACTION',
      details: item.details || '',
      amount: item.amount,
      icon: item.icon,
      created_at: item.timestamp
    }]));
  }
}

// Synchronisation automatique et traçabilité des utilisateurs dans Supabase (Profiles & User Connections)
function syncUserProfileToSupabase(profile, userAgent = 'API Backend Server (Vercel)') {
  if (!supabaseServerClient || !profile || !profile.phone) return;
  try {
    const pFirst = profile.firstName || (profile.name ? profile.name.split(' ')[0] : 'Utilisateur');
    const pLast = profile.lastName || (profile.name ? profile.name.split(' ').slice(1).join(' ') : 'Difonsé');
    const pOrg = profile.shopName || profile.garageName || profile.organization || '';
    const pHub = profile.location || profile.hub || 'Dakar';
    const pAddr = profile.address || profile.deliveryAddress || null;
    const rawGps = profile.gps || profile.deliveryGps || null;
    const pGps = rawGps && typeof rawGps === 'object' ? JSON.stringify(rawGps) : rawGps;
    const pRole = profile.role || 'buyer';
    const pScore = Number(profile.solvencyScore) || 98;
    const pStatus = profile.solvencyStatus || (pRole === 'seller' ? 'Vendeur Certifié' : 'Solvable Vérifié');

    const row = {
      phone: profile.phone,
      first_name: pFirst,
      last_name: pLast,
      role: pRole,
      organization: pOrg,
      hub: pHub,
      address: pAddr,
      gps: pGps,
      solvency_score: pScore,
      solvency_status: pStatus,
      last_login: new Date().toISOString()
    };
    // Champs absents de la requête : ne pas les envoyer, sinon l'upsert effacerait la valeur existante.
    const vCode = profile.vendorCode || profile.vendor_code;
    if (vCode) row.vendor_code = vCode;
    if (profile.email) row.email = profile.email;
    if (profile.availableBalance != null) row.available_balance = Number(profile.availableBalance) || 0;
    if (profile.totalSales != null) row.total_sales = Number(profile.totalSales) || 0;

    queueWrite('profiles', supabaseServerClient.from('profiles').upsert([row], { onConflict: 'phone' }));
    queueWrite('user_connections', supabaseServerClient.from('user_connections').insert([{
      first_name: pFirst,
      last_name: pLast,
      phone: profile.phone,
      role: pRole,
      organization: pOrg,
      hub: pHub,
      solvency_score: pScore,
      user_agent: userAgent,
      connected_at: new Date().toISOString()
    }]));
  } catch (e) {}
}

// ----------------- PROTECTION DES ROUTES SUPER ADMIN -----------------
// Routes réservées à l'admin : garder cette liste identique à $script:AdminRoutes dans server.ps1.
const ADMIN_ROUTES = new Set([
  'GET /stats',
  'GET /activities',
  'GET /orders',
  'GET /disputes',
  'POST /disputes/arbitrate',
  'GET /payouts',
  'GET /users',
  'GET /profiles',
  'GET /connections',
  'GET /admin/session',
  'GET /voice-demands',
  'GET /voice-analytics',
  'POST /voice-settings',
  'POST /lexicon/term',
  'POST /lexicon/variant',
  'GET /lexicon/export-csv',
  'POST /lexicon/import-csv'
]);
const ADMIN_TOKEN_TTL_MS = 8 * 60 * 60 * 1000;

function safeEqual(a, b) {
  const ha = crypto.createHash('sha256').update(String(a)).digest();
  const hb = crypto.createHash('sha256').update(String(b)).digest();
  return crypto.timingSafeEqual(ha, hb);
}

// Signature HMAC dérivée de ADMIN_PASSWORD : changer le mot de passe invalide tous les jetons.
function signAdminExpiry(expiry) {
  const key = `${process.env.ADMIN_TOKEN_SECRET || ''}:${process.env.ADMIN_PASSWORD}`;
  return crypto.createHmac('sha256', key).update(`difonse_admin.${expiry}`).digest('hex');
}

function createAdminToken() {
  const expiry = Date.now() + ADMIN_TOKEN_TTL_MS;
  return `${expiry}.${signAdminExpiry(expiry)}`;
}

function isAdminRequest(req) {
  if (!process.env.ADMIN_PASSWORD) return false;
  const match = /^Bearer (\d{13})\.([0-9a-f]{64})$/.exec(String((req.headers && req.headers.authorization) || ''));
  if (!match || Number(match[1]) <= Date.now()) return false;
  return safeEqual(match[2], signAdminExpiry(match[1]));
}

// ----------------- ACTIONS ACHETEUR / VENDEUR SUR UNE COMMANDE -----------------
// Qui peut agir (en plus de l'admin) et à quelles étapes : garder identique à $script:OrderActions dans server.ps1.
// Le numéro de téléphone n'est pas une preuve d'identité forte : à remplacer par une vraie session (OTP).
const ORDER_ACTIONS = {
  advance: { party: 'seller', steps: [2] },
  confirm: { party: 'buyer', steps: [3] },
  return: { party: 'buyer', steps: [3] },
  cancel: { party: 'buyer', steps: [2, 3] },
  dispute: { party: 'buyer', steps: [2, 3] }
};

function samePhone(a, b) {
  const da = String(a || '').replace(/[^0-9]/g, '').slice(-9);
  const db = String(b || '').replace(/[^0-9]/g, '').slice(-9);
  return da.length === 9 && da === db;
}

// Renvoie null si l'action est permise, sinon { status, error }.
function checkOrderAction(action, order, body, isAdmin) {
  if (isAdmin) return null;
  const rule = ORDER_ACTIONS[action];
  const ownerPhone = rule.party === 'seller' ? order.vendorPhone : order.clientPhone;
  if (!samePhone(body.phone, ownerPhone)) {
    return { status: 403, error: "Cette commande n'est pas rattachée à votre compte." };
  }
  if (!rule.steps.includes(Number(order.step))) {
    return { status: 409, error: "Cette action n'est plus possible à l'étape actuelle de la commande." };
  }
  return null;
}

// Handler HTTP principal compatible Vercel Serverless & Node.js
module.exports = async function handler(req, res) {
  // En-têtes CORS universels
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');

  if (req.method === 'OPTIONS') {
    res.statusCode = 200;
    return res.end();
  }

  const parsedUrl = url.parse(req.url, true);
  let pathname = parsedUrl.pathname || '/';

  // Normalisation du chemin (supprime /api si présent ou double slash)
  if (!pathname.startsWith('/api') && !pathname.startsWith('/')) {
    pathname = '/' + pathname;
  }
  const route = pathname.replace(/^\/api/, '');

  // Helper pour lire le body JSON
  async function parseBody() {
    if (req.body && typeof req.body === 'object') return req.body;
    return new Promise((resolve) => {
      let data = '';
      req.on('data', chunk => { data += chunk; });
      req.on('end', () => {
        try {
          resolve(data ? JSON.parse(data) : {});
        } catch (e) {
          resolve({});
        }
      });
    });
  }

  // Réponse JSON standard (après la fin des écritures secondaires)
  async function sendJson(statusCode, data) {
    await flushWrites();
    res.statusCode = statusCode;
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.end(JSON.stringify(data));
  }

  const sendDbError = () => sendJson(503, { success: false, error: "La base de données ne répond pas. Veuillez réessayer." });

  const isAdmin = isAdminRequest(req);
  if (ADMIN_ROUTES.has(`${req.method} ${route}`) && !isAdmin) {
    return sendJson(401, { success: false, error: "Accès réservé au Super Admin. Veuillez vous reconnecter." });
  }

  // GET /api/admin/session (Vérifie que le jeton est toujours valide)
  if (route === '/admin/session' && req.method === 'GET') {
    return sendJson(200, { success: true });
  }

  // ROUTE 0: GET /api/supabase/health
  if (route === '/supabase/health' && req.method === 'GET') {
    return sendJson(200, {
      status: "connected",
      supabaseUrl: SUPABASE_URL,
      publishableKey: SUPABASE_PUBLISHABLE_KEY,
      jwksUrl: SUPABASE_JWKS_URL,
      serverClientReady: !!supabaseServerClient,
      usesServerKey: USES_SERVER_KEY
    });
  }

  // ROUTE 1: GET /api/stats (Calculé directement depuis Supabase — zéro instabilité)
  if (route === '/stats' && req.method === 'GET') {
    const [liveOrders, liveProducts, liveActivities] = await Promise.all([
      fetchOrdersFromSupabase(),
      fetchProductsFromSupabase(),
      fetchActivitiesFromSupabase('all')
    ]);
    let totRetainer = 0;
    let totVendorPayouts = 0;
    let totGmv = 0;
    let activeCount = 0;
    let totPendingRefunds = 0;

    liveOrders.forEach(o => {
      if (o.step >= 5) return; // Exclure annulées / retournées du GMV actif
      totGmv += (o.totalPaid || 0);
      const ret = (o.platformRetainer != null) ? o.platformRetainer : (o.commission || Math.round((o.vendorBankPrice || 0) * 0.05));
      totRetainer += ret;
      const vNet = (o.vendorNetPrice != null) ? o.vendorNetPrice : (o.vendorBankPrice || (o.totalPaid - ret));
      totVendorPayouts += vNet;
      if (o.step < 4) {
        activeCount++;
      }
    });

    disputes.forEach(d => {
      if (d.status === 'OPEN') {
        totPendingRefunds += (d.amount || 0);
      }
    });

    const openDisputesCount = disputes.filter(d => d.status === 'OPEN').length;

    return sendJson(200, {
      totalCommissions: totRetainer,
      totalRetainers: totRetainer,
      totalVendorPayouts: totVendorPayouts,
      totalGMV: totGmv,
      activeOrders: activeCount,
      activeEscrowOrders: activeCount,
      pendingRefundsAmount: totPendingRefunds,
      openDisputesCount: openDisputesCount,
      totalProducts: liveProducts.length,
      totalActivities: liveActivities.length,
      totalPayouts: payouts.length,
      activityCounts: {
        buyer: liveActivities.filter(a => a.section === 'buyer').length,
        seller: liveActivities.filter(a => a.section === 'seller').length,
        platform: liveActivities.filter(a => a.section === 'platform' || a.section === 'escrow').length,
        total: liveActivities.length
      }
    });
  }

  // ROUTE 2: GET /api/activities (Direct depuis Supabase, triées du plus récent au plus ancien)
  if (route === '/activities' && req.method === 'GET') {
    const sec = parsedUrl.query.section;
    const liveActs = await fetchActivitiesFromSupabase(sec, true);
    return liveActs ? sendJson(200, liveActs) : sendDbError();
  }

  // ROUTE 3: POST /api/activities
  if (route === '/activities' && req.method === 'POST') {
    const body = await parseBody();
    logActivity(body.section, body.actor, body.action, body.details, body.amount, body.icon);
    return sendJson(200, { success: true, message: 'Activity logged' });
  }

  // ROUTE 4: GET /api/products (Direct depuis Supabase)
  if (route === '/products' && req.method === 'GET') {
    const liveProds = await fetchProductsFromSupabase(true);
    return liveProds ? sendJson(200, liveProds) : sendDbError();
  }

  // ROUTE 5: POST /api/products
  if (route === '/products' && req.method === 'POST') {
    const body = await parseBody();
    const bPrice = Number(body.bankPrice) || 0;
    const comm = Math.round(bPrice * 0.05);
    const pubPrice = bPrice + comm;

    const img = (body.image && typeof body.image === 'string') ? body.image.trim() : "";
    const gallery = (Array.isArray(body.gallery) && body.gallery.length > 0)
      ? body.gallery.filter(Boolean)
      : (img ? [img] : []);

    const condLabel = body.conditionLabel || (body.condition === "neuf" ? "Neuf d'Origine OEM" : (body.condition === "occasion" ? "Occasion Testée" : "Adaptable Certifié"));
    const oemCode = body.oem || "OEM-" + Math.floor(1000 + Math.random() * 9000);
    const veh = body.vehicle || "Toyota Hilux Vigo 2.5 D-4D";

    const desc = body.description || `Pièce ${body.name || 'détachée'} (${condLabel}) certifiée compatible pour ${veh}. Contrôlée et testée sur banc d'essai à Dakar avant mise en stock. Conforme aux spécifications constructeur avec garantie conformité Difonsé de 2 jours après livraison.`;

    const specs = (body.specs && typeof body.specs === 'object') ? body.specs : {
      oem: oemCode,
      brand: body.brand || "OEM Constructeur",
      vehicle: veh,
      engine: body.engine || "2.5 D-4D / 3.0 D-4D Diesel",
      years: body.years || "2005 - 2016",
      position: body.position || "Compartiment Moteur / Châssis",
      power: body.power || "Standard OEM vérifié",
      testing: "Testé et certifié opérationnel 100% sur banc d'essai",
      warranty: "Garantie Difonsé 2 jours (48h pour montage mécanicien)"
    };

    const vCode = body.vendorCode || body.vendor_code || ("VND-" + (body.vendorPhone ? body.vendorPhone.replace(/[^0-9]/g, '').slice(-6) : Math.floor(100000 + Math.random() * 900000)));
    const vPhone = body.vendorPhone || body.vendor_phone || "";

    const prodNameVal = body.name || body.title || "Pièce Auto";
    // Auto-liaison automatique au lexique Super Admin si le vendeur n'a pas sélectionné manuellement le terme
    let resolvedPartTermId = body.partTermId || body.part_term_id || null;
    let resolvedPartTermCode = body.partTermCode || body.part_term_code || null;
    if ((!resolvedPartTermId || !resolvedPartTermCode) && prodNameVal) {
      try {
        const { partTerms } = await loadLexiconDataset();
        const inferred = voiceEngine.matchProductToLexiconTerm(prodNameVal, partTerms);
        if (inferred) {
          resolvedPartTermId = resolvedPartTermId || inferred.id;
          resolvedPartTermCode = resolvedPartTermCode || inferred.code;
        }
      } catch (e) {}
    }

    const newP = {
      id: body.id || ("p_" + Date.now()),
      name: prodNameVal,
      oem: oemCode,
      vehicle: veh,
      category: body.category,
      condition: body.condition,
      conditionLabel: condLabel,
      bankPrice: bPrice,
      commission: comm,
      publicPrice: pubPrice,
      vendorId: body.vendorId || "usr_seller_1",
      vendor: body.vendor || "Boutique Modou Pikine",
      vendorCode: vCode,
      vendorPhone: vPhone,
      hub: body.hub || "Pikine",
      image: img,
      gallery: gallery,
      description: desc,
      specs: specs,
      stock: Number(body.stock) || 1,
      compatibleCar: body.compatibleCar || veh,
      partTermId: resolvedPartTermId,
      partTermCode: resolvedPartTermCode,
      createdAt: body.createdAt || new Date().toISOString()
    };

    if (supabaseServerClient) {
      const saved = await runWrite('products', supabaseServerClient.from('products').upsert([{
        id: newP.id,
        name: newP.name,
        oem: newP.oem,
        vehicle: newP.vehicle,
        category: newP.category,
        condition: newP.condition,
        condition_label: newP.conditionLabel,
        bank_price: newP.bankPrice,
        commission: newP.commission,
        public_price: newP.publicPrice,
        vendor: newP.vendor,
        vendor_id: newP.vendorId,
        vendor_code: newP.vendorCode,
        vendor_phone: newP.vendorPhone,
        hub: newP.hub,
        stock: newP.stock,
        image: newP.image,
        compatible_car: newP.compatibleCar,
        part_term_id: newP.partTermId,
        part_term_code: newP.partTermCode,
        created_at: newP.createdAt
      }], { onConflict: 'id' }));
      if (!saved) return sendDbError();
    }

    products = [newP, ...products.filter(p => p.id !== newP.id)];
    saveDataFile('products.json', products);
    logActivity("seller", newP.vendor, "ADD_PRODUCT", `Mise en vente: ${newP.name} (Prix banque: ${newP.bankPrice} FCFA | Client: ${newP.publicPrice} FCFA)`, newP.bankPrice, "add_circle");

    if (supabaseServerClient) {
      try {
        // §5.3 : Enrichissement lexique depuis le vendeur (« Autres noms utilisés par vos clients »)
        if (newP.partTermId && body.suggestedVariants) {
          const rawAliases = Array.isArray(body.suggestedVariants)
            ? body.suggestedVariants
            : String(body.suggestedVariants).split(/[,;|]/);
          const cleanAliases = rawAliases.map(s => String(s || '').trim()).filter(s => s.length >= 2);
          for (const alias of cleanAliases) {
            const norm = voiceEngine.normalizeVoiceText(alias);
            if (!norm) continue;
            queueWrite('part_term_variants', supabaseServerClient.from('part_term_variants').insert([{
              part_term_id: newP.partTermId,
              text: alias,
              normalized: norm,
              source: 'VENDEUR',
              language: 'FR',
              status: 'A_VALIDER',
              hits: 0
            }]));
            logActivity("seller", newP.vendor, "LEXICON_VARIANT_SUGGESTED", `Variante vendeur proposée pour ${newP.partTermCode || newP.name} : « ${alias} »`, 0, "record_voice_over");
          }
        }
      } catch (e) {}
    }

    return sendJson(200, { success: true, product: newP });
  }

  // ROUTE 5-B: POST /api/products/update (Modifier nom, spécifications, prix, stock d'une pièce)
  if (route === '/products/update' && req.method === 'POST') {
    const body = await parseBody();
    if (!body || !body.id) return sendJson(400, { error: "ID de pièce requis" });
    const found = products.find(p => p.id === body.id);
    const bPrice = body.bankPrice != null ? (Number(body.bankPrice) || 0) : (found ? Number(found.bankPrice) || 0 : 0);
    const comm = Math.round(bPrice * 0.05);
    const pubPrice = bPrice + comm;
    const condVal = body.condition || (found ? found.condition : "occasion");
    const condLbl = condVal === "neuf" ? "Neuf d'Origine OEM" : (condVal === "occasion" ? "Occasion Testée" : "Adaptable Certifié");

    if (found) {
      if (body.name) found.name = body.name;
      if (body.oem != null) {
        found.oem = body.oem;
        if (found.specs) found.specs.oem = body.oem;
      }
      if (body.vehicle) {
        found.vehicle = body.vehicle;
        found.compatibleCar = body.vehicle;
        if (found.specs) found.specs.vehicle = body.vehicle;
      }
      if (body.category) found.category = body.category;
      found.condition = condVal;
      found.conditionLabel = condLbl;
      found.bankPrice = bPrice;
      found.commission = comm;
      found.publicPrice = pubPrice;
      if (body.stock != null) found.stock = Number(body.stock);
      if (body.image != null) {
        found.image = body.image;
        found.gallery = body.image ? [body.image] : [];
      }
      if (Array.isArray(body.gallery)) found.gallery = body.gallery;
      if (body.description) found.description = body.description;
      if (body.specs && typeof body.specs === 'object') {
        found.specs = Object.assign({}, found.specs || {}, body.specs);
      }
      saveDataFile('products.json', products);
      logActivity("seller", found.vendor, "UPDATE_PRODUCT", `Modification pièce: ${found.name} (Prix net: ${found.bankPrice} FCFA, Stock: ${found.stock})`, found.bankPrice, "edit");
    }

    if (supabaseServerClient) {
      try {
        const supaUpdate = {
          bank_price: bPrice,
          commission: comm,
          public_price: pubPrice,
          condition: condVal,
          condition_label: condLbl
        };
        if (body.name) supaUpdate.name = body.name;
        if (body.oem != null) supaUpdate.oem = body.oem;
        if (body.vehicle) { supaUpdate.vehicle = body.vehicle; supaUpdate.compatible_car = body.vehicle; }
        if (body.category) supaUpdate.category = body.category;
        if (body.stock != null) supaUpdate.stock = Number(body.stock);
        if (body.image != null) supaUpdate.image = body.image;
        const saved = await runWrite('products', supabaseServerClient.from('products').update(supaUpdate).eq('id', body.id));
        if (!saved) return sendDbError();
      } catch (e) {}
    }

    return sendJson(200, { success: true, product: found || { ...body, bankPrice: bPrice, commission: comm, publicPrice: pubPrice, conditionLabel: condLbl } });
  }

  // ROUTE 5-C: POST /api/products/delete (Enlever une pièce du catalogue)
  if (route === '/products/delete' && req.method === 'POST') {
    const body = await parseBody();
    if (!body || !body.id) return sendJson(400, { error: "ID de pièce requis" });
    const idx = products.findIndex(p => p.id === body.id);
    if (idx !== -1) {
      const removed = products.splice(idx, 1)[0];
      saveDataFile('products.json', products);
      logActivity("seller", removed.vendor, "DELETE_PRODUCT", `Pièce retirée du catalogue: ${removed.name}`, 0, "delete");
    }
    if (supabaseServerClient) {
      try {
        const deleted = await runWrite('products', supabaseServerClient.from('products').delete().eq('id', body.id));
        if (!deleted) return sendDbError();
      } catch (e) {}
    }
    return sendJson(200, { success: true, id: body.id });
  }

  // ROUTE 6: GET /api/orders (Direct depuis Supabase, triées strictement du plus récent au plus ancien)
  if (route === '/orders' && req.method === 'GET') {
    const liveOrders = await fetchOrdersFromSupabase(true);
    return liveOrders ? sendJson(200, liveOrders) : sendDbError();
  }

  // ROUTE 7: POST /api/orders (Paiement Direct Vendeur & Retainer Plateforme - Unitaire ou Panier Multi-pièces)
  if (route === '/orders' && req.method === 'POST') {
    const body = await parseBody();

    const rawItems = (body.items && Array.isArray(body.items) && body.items.length > 0)
      ? body.items
      : [body];

    const createdOrders = [];

    for (const item of rawItems) {
      const cmdId = item.id || (rawItems.length === 1 && body.id) || ("CMD-" + Math.floor(1000 + Math.random() * 9000));
      const pkCode = item.pickupCode || (rawItems.length === 1 && body.pickupCode) || ("PK-" + Math.floor(100 + Math.random() * 900));
      const ordCreatedAt = item.createdAt || body.createdAt || new Date().toISOString();
      const vBank = Number(item.vendorBankPrice) || Number(item.vendorNetPrice) || Number(item.bankPrice) || 0;
      const retainer = Number(item.platformRetainer) || Number(item.commission) || Math.round(vBank * 0.05);
      const total = Number(item.totalPaid) || (vBank + retainer);

      const clientFirstName = item.clientFirstName || body.clientFirstName || (body.clientName ? body.clientName.split(' ')[0] : 'Acheteur');
      const clientLastName = item.clientLastName || body.clientLastName || (body.clientName ? body.clientName.split(' ').slice(1).join(' ') : 'Difonsé');
      const clientFullName = item.clientName || body.clientName || `${clientFirstName} ${clientLastName}`.trim();
      const clientPhone = item.clientPhone || body.clientPhone || '';
      const clientEmail = item.clientEmail || body.clientEmail || '';
      const solvencyScore = Number(item.solvencyScore || body.solvencyScore || 98);
      const solvencyStatus = item.solvencyStatus || body.solvencyStatus || 'Solvable Vérifié';
      const provider = item.provider || body.provider || "Wave";

      const vCode = item.vendorCode || body.vendorCode || "";
      const vPhone = item.vendorPhone || body.vendorPhone || "";
      const vHub = item.vendorShopLocation || item.hub || body.hub || "Dakar";

      const newO = {
        id: cmdId,
        productId: item.productId || item.id,
        partName: item.partName || item.name,
        clientFirstName: clientFirstName,
        clientLastName: clientLastName,
        clientName: clientFullName,
        clientPhone: clientPhone,
        clientEmail: clientEmail,
        notificationChannel: item.notificationChannel || body.notificationChannel || 'sms',
        deliveryAddress: item.deliveryAddress || body.deliveryAddress || clientFullName,
        deliveryNotes: item.deliveryNotes || body.deliveryNotes || '',
        deliveryGps: item.deliveryGps || body.deliveryGps || null,
        solvencyScore: solvencyScore,
        solvencyStatus: solvencyStatus,
        vendorId: item.vendorId || "",
        vendorName: item.vendorName || item.vendor || "Boutique Vendeur",
        vendorCode: vCode,
        vendorPhone: vPhone,
        vendorShopLocation: vHub,
        vendorBankPrice: vBank,
        vendorNetPrice: vBank,
        commission: retainer,
        platformRetainer: retainer,
        totalPaid: total,
        provider: provider,
        pickupCode: pkCode,
        step: 2,
        stepLabel: "Payé par Difonsé · Tiak-Tiak en route vers le vendeur",
        vendorPaymentStatus: "PAID_DIRECT",
        actionRequired: `Vendeur : Remettre la pièce payée au coursier contre le code ${pkCode}`,
        timeline: `Acheteur débité via ${provider}. Retainer Difonsé prélevé (${retainer} FCFA). Vendeur payé directement (${vBank} FCFA). Livraison : ${item.deliveryAddress || body.deliveryAddress || 'Dakar'}`,
        createdAt: ordCreatedAt
      };

      createdOrders.push(newO);
    }

    // Tout le panier est enregistré d'un bloc. Insert (et non upsert) : une commande existante n'est jamais écrasée.
    if (supabaseServerClient) {
      const saved = await runWrite('orders', supabaseServerClient.from('orders').insert(createdOrders.map(o => ({
        id: o.id,
        product_id: o.productId,
        part_name: o.partName,
        client_first_name: o.clientFirstName,
        client_last_name: o.clientLastName,
        client_name: o.clientName,
        client_phone: o.clientPhone,
        client_email: o.clientEmail || null,
        notification_channel: o.notificationChannel,
        delivery_address: o.deliveryAddress,
        delivery_notes: o.deliveryNotes,
        delivery_gps: o.deliveryGps,
        solvency_score: o.solvencyScore,
        solvency_status: o.solvencyStatus,
        vendor_id: o.vendorId,
        vendor_code: o.vendorCode,
        vendor_name: o.vendorName,
        vendor_shop_location: o.vendorShopLocation,
        vendor_phone: o.vendorPhone,
        payment_provider: o.provider,
        vendor_bank_price: o.vendorBankPrice,
        vendor_net_price: o.vendorNetPrice,
        commission: o.commission,
        platform_retainer: o.platformRetainer,
        total_paid: o.totalPaid,
        pickup_code: o.pickupCode,
        step: o.step,
        step_label: o.stepLabel,
        vendor_payment_status: o.vendorPaymentStatus,
        action_required: o.actionRequired,
        timeline: o.timeline,
        created_at: o.createdAt
      }))));
      if (!saved) return sendDbError();
    }

    for (const [index, newO] of createdOrders.entries()) {
      const item = rawItems[index];
      const { vendorCode: vCode, vendorBankPrice: vBank, platformRetainer: retainer, provider, clientEmail } = newO;
      orders = [newO, ...orders.filter(o => o.id !== newO.id)];

      users.forEach(u => {
        if (u.id === newO.vendorId || (vCode && u.vendorCode === vCode) || (u.shopName && u.shopName === newO.vendorName)) {
          u.availableBalance = (u.availableBalance || 0) + vBank;
          u.totalSales = (u.totalSales || 0) + vBank;
          u.totalRetainerPaid = (u.totalRetainerPaid || 0) + retainer;
          u.escrowBalance = 0;
        }
      });

      logActivity("buyer", newO.clientName, "ORDER_PLACED", `Commande payée via ${provider} : ${newO.partName} (${newO.totalPaid} FCFA)`, newO.totalPaid, "shopping_bag");
      logActivity("platform", "Plateforme Difonsé", "RETAINER_COLLECTED", `Retainer plateforme prélevé : ${retainer} FCFA sur commande ${newO.id}`, retainer, "savings");
      logActivity("seller", newO.vendorName, "DIRECT_PAYMENT_RECEIVED", `Paiement direct reçu : ${vBank} FCFA pour ${newO.partName}`, vBank, "payments");

      syncUserProfileToSupabase({
        phone: newO.clientPhone,
        firstName: newO.clientFirstName,
        lastName: newO.clientLastName,
        email: clientEmail,
        role: 'buyer',
        organization: body.garageName || 'Client Difonsé',
        hub: 'Dakar',
        address: newO.deliveryAddress,
        deliveryGps: newO.deliveryGps,
        solvencyScore: newO.solvencyScore,
        solvencyStatus: newO.solvencyStatus
      });

      // Actualisation immédiate du stock catalogue dans la base de données après vente
      const soldQty = Math.max(1, Number(item.qty || item.quantity) || 1);
      if (newO.productId) {
        const localProdIdx = products.findIndex(p => p.id === newO.productId);
        if (localProdIdx !== -1) {
          const curLocalStock = products[localProdIdx].stock != null ? Number(products[localProdIdx].stock) : 1;
          const nextLocalStock = curLocalStock - soldQty;
          if (nextLocalStock <= 0) {
            products.splice(localProdIdx, 1);
          } else {
            products[localProdIdx].stock = nextLocalStock;
          }
        }
        if (supabaseServerClient) {
          try {
            const { data: prodRow } = await supabaseServerClient
              .from('products')
              .select('id, stock')
              .eq('id', newO.productId)
              .maybeSingle();
            if (prodRow) {
              const curDbStock = prodRow.stock != null ? Number(prodRow.stock) : 1;
              const nextDbStock = curDbStock - soldQty;
              if (nextDbStock <= 0) {
                await supabaseServerClient.from('products').delete().eq('id', newO.productId);
              } else {
                await supabaseServerClient.from('products').update({ stock: nextDbStock }).eq('id', newO.productId);
              }
            }
          } catch (e) {}
        }
      }

      // Notification automatique aux 2 parties (Acheteur + Vendeur)
      await notifyBothParties(newO, 'ORDER_PLACED', { buyerEmail: clientEmail });
    }

    saveDataFile('products.json', products);
    saveDataFile('orders.json', orders);
    saveDataFile('users.json', users);

    return sendJson(200, {
      success: true,
      count: createdOrders.length,
      order: createdOrders[0],
      orders: createdOrders
    });
  }

  // ROUTE 8: POST /api/orders/advance (Persiste directement dans Supabase + notifie les 2 parties)
  if (route === '/orders/advance' && req.method === 'POST') {
    const body = await parseBody();
    const orderId = body.id || body.orderId;
    const found = await fetchOrderById(orderId);
    if (!found) return sendJson(404, { error: "Commande introuvable" });
    const denied = checkOrderAction('advance', found, body, isAdmin);
    if (denied) return sendJson(denied.status, { success: false, error: denied.error });

    found.step = 3;
    found.stepLabel = "Pièce livrée au Garage · Montage & Essai en cours (48h)";
    found.actionRequired = "Mécanicien : Tester la pièce sur le véhicule et valider conformité";
    found.timeline = `Remise effectuée au coursier avec code ${found.pickupCode || 'PK'}. Délai d'essai 48h démarré.`;

    orders = [found, ...orders.filter(o => o.id !== found.id)];
    saveDataFile('orders.json', orders);

    if (supabaseServerClient) {
      try {
        await supabaseServerClient.from('orders').update({
          step: 3,
          step_label: found.stepLabel,
          action_required: found.actionRequired,
          timeline: found.timeline
        }).eq('id', found.id);
      } catch (e) {}
    }

    logActivity("seller", found.vendorName, "COURIER_PICKUP", `Pièce remise au coursier pour ${found.id} contre code ${found.pickupCode || ''}`, 0, "local_shipping");
    logActivity("platform", "Plateforme Difonsé", "TEST_PERIOD_STARTED", `Délai d'essai 48h démarré pour ${found.id}`, 0, "timer");
    await notifyBothParties(found, 'ORDER_ADVANCE');

    return sendJson(200, { success: true, order: found });
  }

  // ROUTE 9: POST /api/orders/confirm (Persiste directement dans Supabase + notifie les 2 parties)
  if (route === '/orders/confirm' && req.method === 'POST') {
    const body = await parseBody();
    const orderId = body.id || body.orderId;
    const found = await fetchOrderById(orderId);
    if (!found) return sendJson(404, { error: "Commande introuvable" });
    const denied = checkOrderAction('confirm', found, body, isAdmin);
    if (denied) return sendJson(denied.status, { success: false, error: denied.error });

    found.step = 4;
    found.stepLabel = "Pièce Conforme Validée · Transaction Clôturée";
    found.actionRequired = "Aucune action requise (Terminé)";
    found.timeline = "Validé conforme par le mécanicien / superviseur. Transaction finalisée avec succès.";

    orders = [found, ...orders.filter(o => o.id !== found.id)];
    saveDataFile('orders.json', orders);

    if (supabaseServerClient) {
      try {
        await supabaseServerClient.from('orders').update({
          step: 4,
          step_label: found.stepLabel,
          action_required: found.actionRequired,
          timeline: found.timeline
        }).eq('id', found.id);
      } catch (e) {}
    }

    logActivity("buyer", found.clientName, "CONFORMITY_CONFIRMED", `Montage validé conforme pour ${found.id}`, 0, "verified");
    logActivity("platform", "Plateforme Difonsé", "TRANSACTION_FINALIZED", `Transaction ${found.id} clôturée : Vendeur ${found.vendorName} rémunéré directement, retainer encaissé`, 0, "task_alt");
    await notifyBothParties(found, 'ORDER_CONFIRMED');

    return sendJson(200, { success: true, order: found });
  }

  // ROUTE 9b: POST /api/orders/return (Persiste dans Supabase + notifie les 2 parties)
  if (route === '/orders/return' && req.method === 'POST') {
    const body = await parseBody();
    const orderId = body.id || body.orderId;
    const found = await fetchOrderById(orderId);
    if (!found) return sendJson(404, { error: "Commande introuvable" });
    const denied = checkOrderAction('return', found, body, isAdmin);
    if (denied) return sendJson(denied.status, { success: false, error: denied.error });

    const reasonText = body.reason || "Pièce non conforme retournée";
    found.step = 5;
    found.status = "RETURNED_REFUNDED";
    found.vendorPaymentStatus = "RETURNED_REFUNDED";
    found.stepLabel = "Pièce Non Conforme Retournée · Remboursement Effectué (Garantie 2 Jours)";
    found.actionRequired = "Coursier Tiak-Tiak : Restituer la pièce au vendeur · Acheteur remboursé via Wave/OM";
    found.timeline = `Garantie conformité 2 jours invoquée : ${reasonText}. Remboursement intégral de ${found.totalPaid} FCFA exécuté vers l'acheteur via ${found.provider}.`;

    orders = [found, ...orders.filter(o => o.id !== found.id)];
    saveDataFile('orders.json', orders);

    if (supabaseServerClient) {
      try {
        await supabaseServerClient.from('orders').update({
          step: 5,
          step_label: found.stepLabel,
          action_required: found.actionRequired,
          timeline: found.timeline,
          vendor_payment_status: "RETURNED_REFUNDED"
        }).eq('id', found.id);
      } catch (e) {}
    }

    const refundRecord = {
      id: "PAY-REF-" + Math.floor(1000 + Math.random() * 9000),
      vendor: found.clientName,
      phone: found.clientPhone || "",
      amount: found.totalPaid,
      provider: found.provider || "Wave",
      status: "COMPLETED",
      statusLabel: "Remboursement Exécuté (Garantie 2 Jours)",
      type: "REFUND_NON_COMPLIANT_PART",
      orderId: found.id,
      createdAt: new Date().toISOString()
    };
    payouts.unshift(refundRecord);
    saveDataFile('payouts.json', payouts);

    logActivity("buyer", found.clientName, "PART_RETURN_REQUESTED", `Retour pièce non conforme sous garantie 2 jours pour ${found.id} (${found.partName})`, found.totalPaid, "replay");
    logActivity("platform", "Plateforme Difonsé", "BUYER_REFUNDED", `Remboursement intégral effectué : ${found.totalPaid} FCFA à ${found.clientName} via ${found.provider}`, found.totalPaid, "payments");
    logActivity("seller", found.vendorName, "RETURN_DISPATCHED", `Coursier Tiak-Tiak mandaté pour restitution de ${found.partName} au vendeur`, 0, "local_shipping");
    await notifyBothParties(found, 'ORDER_RETURNED', { reason: reasonText });

    return sendJson(200, { success: true, order: found });
  }

  // ROUTE 9c: POST /api/orders/cancel (Annulation par l'acheteur OU par le Super Admin + notification bilatérale)
  if (route === '/orders/cancel' && req.method === 'POST') {
    const body = await parseBody();
    const orderId = body.id || body.orderId;
    const cancelledBy = isAdmin ? String(body.cancelledBy || 'admin').toLowerCase() : 'buyer';
    const found = await fetchOrderById(orderId);
    if (!found) return sendJson(404, { error: "Commande introuvable" });
    const denied = checkOrderAction('cancel', found, body, isAdmin);
    if (denied) return sendJson(denied.status, { success: false, error: denied.error });

    const reasonText = body.reason || (cancelledBy === 'buyer' ? "Annulation demandée par l'acheteur" : "Annulation par le Superviseur Difonsé");
    found.step = 5;
    found.status = "CANCELLED";
    found.vendorPaymentStatus = cancelledBy === 'buyer' ? "CANCELLED_BY_BUYER" : "CANCELLED_REFUNDED";
    found.stepLabel = cancelledBy === 'buyer'
      ? "Commande Annulée par l'Acheteur · Remboursement Déclenché"
      : "Commande Annulée par le Super Admin · Acheteur Remboursé";
    found.actionRequired = `Commande annulée (${cancelledBy === 'buyer' ? 'Acheteur' : 'Superviseur'}). Remboursement intégral via ${found.provider || 'Wave'}.`;
    found.timeline = `${found.stepLabel} : ${reasonText}. Remboursement de ${found.totalPaid} FCFA exécuté vers l'acheteur via ${found.provider || 'Wave'}.`;

    orders = [found, ...orders.filter(o => o.id !== found.id)];
    saveDataFile('orders.json', orders);

    if (supabaseServerClient) {
      try {
        await supabaseServerClient.from('orders').update({
          step: 5,
          step_label: found.stepLabel,
          action_required: found.actionRequired,
          timeline: found.timeline,
          vendor_payment_status: found.vendorPaymentStatus
        }).eq('id', found.id);
      } catch (e) {}
    }

    const cancelRefund = {
      id: "PAY-CAN-" + Math.floor(1000 + Math.random() * 9000),
      vendor: found.clientName,
      phone: found.clientPhone || "",
      amount: found.totalPaid,
      provider: found.provider || "Wave",
      status: "COMPLETED",
      statusLabel: cancelledBy === 'buyer' ? "Annulée par l'Acheteur · Remboursée" : "Commande Annulée · Remboursement Effectué",
      type: "ORDER_CANCELLED_REFUND",
      orderId: found.id,
      createdAt: new Date().toISOString()
    };
    payouts.unshift(cancelRefund);
    saveDataFile('payouts.json', payouts);

    logActivity(
      cancelledBy === 'buyer' ? "buyer" : "platform",
      cancelledBy === 'buyer' ? (found.clientName || "Acheteur") : "Super Admin",
      cancelledBy === 'buyer' ? "ORDER_CANCELLED_BY_BUYER" : "ORDER_CANCELLED",
      `Commande ${found.id} annulée (${reasonText}). Remboursement de ${found.totalPaid} FCFA déclenché.`,
      found.totalPaid,
      "cancel"
    );

    await notifyBothParties(found, 'ORDER_CANCELLED', { reason: reasonText, cancelledBy });

    return sendJson(200, { success: true, order: found });
  }
  if (route === '/orders/dispute' && req.method === 'POST') {
    const body = await parseBody();
    const foundOrder = await fetchOrderById(body.orderId);
    if (!foundOrder) return sendJson(404, { error: "Commande introuvable" });
    const denied = checkOrderAction('dispute', foundOrder, body, isAdmin);
    if (denied) return sendJson(denied.status, { success: false, error: denied.error });

    foundOrder.step = 5;
    foundOrder.stepLabel = "Litige Ouvert · Arbitrage en Cours";
    foundOrder.actionRequired = "Superviseur : Arbitrage contradictoire requis";
    foundOrder.timeline = "Litige déclaré par le garage : " + body.reason;
    orders = [foundOrder, ...orders.filter(o => o.id !== foundOrder.id)];
    saveDataFile('orders.json', orders);

    if (supabaseServerClient) {
      try {
        await supabaseServerClient.from('orders').update({
          step: 5,
          step_label: foundOrder.stepLabel,
          action_required: foundOrder.actionRequired,
          timeline: foundOrder.timeline
        }).eq('id', foundOrder.id);
      } catch (e) {}
    }

    const newDisp = {
      id: "DIF-" + new Date().getFullYear() + "-" + Math.floor(100000 + Math.random() * 900000),
      orderId: body.orderId,
      partName: foundOrder.partName,
      buyerName: foundOrder.clientName,
      buyerPhone: foundOrder.clientPhone,
      vendorName: foundOrder.vendorName,
      vendorPhone: foundOrder.vendorPhone || "",
      amount: foundOrder.totalPaid,
      provider: foundOrder.provider,
      reason: body.reason,
      buyerStatement: body.buyerStatement,
      vendorStatement: "En attente de retour de la pièce pour vérification en boutique.",
      status: "OPEN",
      statusLabel: "Litige Ouvert · Fonds Gelés",
      actionRequired: "Arbitrage Superviseur requis (Remboursement ou Déblocage)",
      createdAt: new Date().toISOString()
    };

    disputes.unshift(newDisp);
    saveDataFile('disputes.json', disputes);

    logActivity("buyer", newDisp.buyerName, "DISPUTE_OPENED", `Litige ouvert ${newDisp.id} pour commande ${newDisp.orderId} (${newDisp.reason})`, newDisp.amount, "report_problem");
    logActivity("arbitration", "Plateforme Difonsé", "DISPUTE_OPENED", `Dossier litige ouvert ${newDisp.id} (${newDisp.amount} FCFA)`, newDisp.amount, "gavel");

    return sendJson(200, { success: true, dispute: newDisp });
  }

  // ROUTE 11: GET /api/disputes
  if (route === '/disputes' && req.method === 'GET') {
    return sendJson(200, disputes);
  }

  // ROUTE 12: POST /api/disputes/arbitrate (SHA-256 Seal)
  if (route === '/disputes/arbitrate' && req.method === 'POST') {
    const body = await parseBody();
    const dId = body.dossierId;
    const decision = body.decision || "REFUND_BUYER";
    let targetDisp = null;

    disputes.forEach(d => {
      if (d.id === dId || d.orderId === dId) {
        d.status = "RESOLVED";
        d.statusLabel = decision === "REFUND_BUYER" ? "Résolu · Remboursement Acheteur Scellé" : "Résolu · Fonds Libérés Vendeur";
        d.actionRequired = "Dossier clos (Archivé)";
        targetDisp = d;
      }
    });
    saveDataFile('disputes.json', disputes);

    // Calcul de l'empreinte cryptographique SHA-256
    const nowStr = new Date().toISOString();
    const amt = targetDisp ? targetDisp.amount : 49500;
    const recip = targetDisp ? targetDisp.buyerName : "Acheteur";
    const rawSign = `${dId}_${amt}_${recip}_${nowStr}_DIFONSE_ARBITRATION_FINAL`;
    const sha256Seal = crypto.createHash('sha256').update(rawSign, 'utf8').digest('hex');

    if (targetDisp) {
      orders.forEach(o => {
        if (o.id === targetDisp.orderId) {
          o.step = 6;
          o.stepLabel = "Remboursement Intégral Scellé SHA-256";
          o.actionRequired = "Dossier archivé · Empreinte " + sha256Seal.substring(0, 12) + "...";
          o.timeline = "Litige clos. Remboursement Wave exécuté avec sceau SHA-256.";
        }
      });
      saveDataFile('orders.json', orders);
    }

    logActivity("arbitration", "Comité d'Arbitrage Difonsé", "ARBITRATION_RESOLVED", `Litige ${dId} scellé SHA-256 (${sha256Seal.substring(0, 16)}...). Remboursement intégral de ${amt} FCFA via Wave.`, amt, "verified_user");

    return sendJson(200, {
      success: true,
      dossierId: dId,
      decision,
      sha256Seal,
      amount: amt,
      status: "RESOLVED",
      message: "Litige scellé et exécuté avec succès."
    });
  }

  // ROUTE 13: GET /api/payouts
  if (route === '/payouts' && req.method === 'GET') {
    return sendJson(200, payouts);
  }

  // ROUTE 14: POST /api/payouts
  if (route === '/payouts' && req.method === 'POST') {
    const body = await parseBody();
    const amt = Number(body.amount) || 0;
    const phone = body.phone;
    const prov = body.provider || "Wave";

    let vUser = users.find(u => u.role === "seller");
    if (vUser && vUser.availableBalance >= amt) {
      vUser.availableBalance -= amt;
    }
    saveDataFile('users.json', users);

    const newPay = {
      id: "pay_" + Math.floor(100 + Math.random() * 900),
      vendorId: vUser ? vUser.id : "usr_seller_1",
      vendorName: vUser ? vUser.shopName : "Boutique Modou",
      amount: amt,
      provider: prov,
      recipientPhone: phone,
      status: "COMPLETED",
      actionRequired: "Aucune (Virement automatique exécuté)",
      timestamp: new Date().toISOString()
    };

    payouts.unshift(newPay);
    saveDataFile('payouts.json', payouts);

    logActivity("seller", newPay.vendorName, "PAYOUT_TRANSFER", `Virement ${prov} effectué avec succès vers ${phone} (${amt} FCFA)`, amt, "arrow_circle_up");

    return sendJson(200, {
      success: true,
      payout: newPay,
      newBalance: vUser ? vUser.availableBalance : 0
    });
  }

  // ROUTE 15: GET /api/users
  if (route === '/users' && req.method === 'GET') {
    return sendJson(200, users);
  }

  // ROUTE 16: POST /api/users/upgrade-seller
  if (route === '/users/upgrade-seller' && req.method === 'POST') {
    const body = await parseBody();
    const newSeller = {
      id: "usr_seller_" + Date.now(),
      role: "seller",
      name: body.name || body.title || "Pièce Auto",
      shopName: body.shopName,
      ninea: body.ninea || "00" + Math.floor(1000000 + Math.random() * 9000000) + "-2K",
      boxNumber: body.boxNumber || "Box #" + Math.floor(10 + Math.random() * 290),
      phone: body.phone,
      hub: body.hub || "Pikine",
      availableBalance: 0,
      totalSales: 0,
      rating: 5.0,
      isOpen: true,
      registeredAt: new Date().toISOString()
    };

    users.unshift(newSeller);
    saveDataFile('users.json', users);

    logActivity("seller", newSeller.shopName, "SELLER_REGISTERED", `Nouvelle boutique créée : ${newSeller.shopName} au hub ${newSeller.hub}`, 0, "store");

    return sendJson(200, { success: true, seller: newSeller });
  }

  // ROUTE 17: POST /api/auth/login
  if (route === '/auth/login' && req.method === 'POST') {
    const body = await parseBody();
    const firstName = (body.firstName || '').trim();
    const lastName = (body.lastName || '').trim();
    const phone = (body.phone || '').trim();
    const role = body.role || 'buyer';

    const cleanPh = phone.replace(/[^0-9]/g, '');
    const isRegisterMode = (body.mode === 'register');
    let matched = null;
    if (!isRegisterMode) {
      if (body.id) {
        matched = users.find(u => u.id === body.id);
      }
      if (!matched && body.vendorCode) {
        matched = users.find(u => u.vendorCode === body.vendorCode && u.role === role);
      }
      if (!matched && cleanPh) {
        const phSuffix = cleanPh.slice(-9);
        matched = users.find(u => {
          const uClean = (u.phone || '').replace(/[^0-9]/g, '');
          return uClean.endsWith(phSuffix) && u.role === role;
        });
      }
    }

    const finalFirst = firstName || (matched ? matched.firstName : '');
    const finalLast = lastName || (matched ? matched.lastName : '');
    const fullName = (finalFirst || finalLast) ? `${finalFirst} ${finalLast}`.trim() : 'Utilisateur Difonsé';

    const userId = matched ? matched.id : (body.id || `usr_${role}_${cleanPh || Date.now()}_${Math.floor(100 + Math.random() * 900)}`);
    const vCode = (matched && matched.vendorCode) || body.vendorCode || `VND-${Math.floor(100000 + Math.random() * 900000)}`;

    const userSession = {
      id: userId,
      vendorCode: role === 'seller' ? vCode : null,
      role: role,
      firstName: finalFirst,
      lastName: finalLast,
      name: fullName,
      phone: phone || (matched ? matched.phone : ''),
      garageName: body.garageName || (matched && matched.garageName) || '',
      shopName: body.shopName || (matched && matched.shopName) || '',
      location: body.location || body.hub || (matched && matched.location) || 'Dakar',
      hub: body.location || body.hub || (matched && matched.hub) || 'Dakar',
      activeCar: body.activeCar || (matched && matched.activeCar) || '',
      solvencyScore: (matched && matched.solvencyScore) || (role === 'buyer' ? 98 : 95),
      solvencyStatus: (matched && matched.solvencyStatus) || (role === 'buyer' ? 'Solvable Vérifié' : 'Vendeur Certifié'),
      solvencyDetails: 'Client vérifié par Wave / Orange Money sans défaut de paiement.',
      availableBalance: (matched && matched.availableBalance != null) ? matched.availableBalance : 0,
      totalSales: (matched && matched.totalSales != null) ? matched.totalSales : 0,
      rating: (matched && matched.rating) || 5.0,
      isOpen: true
    };

    // Sauvegarde en mémoire & persistante du profil utilisateur (par id ou vendorCode)
    const matchIdx = isRegisterMode ? -1 : users.findIndex(u => u.id === userSession.id || (userSession.vendorCode && u.vendorCode === userSession.vendorCode));
    if (matchIdx >= 0) {
      users[matchIdx] = { ...users[matchIdx], ...userSession };
    } else {
      users.push(userSession);
    }
    saveDataFile('users.json', users);

    // Synchronisation automatique et instantanée dans Supabase (Profiles & User Connections)
    syncUserProfileToSupabase({
      ...userSession,
      email: (body.email || '').trim(),
      availableBalance: matched ? matched.availableBalance : null,
      totalSales: matched ? matched.totalSales : null
    });

    logActivity(userSession.role, userSession.name, "LOGIN", `Connexion réussie : ${userSession.name} (${userSession.role === 'buyer' ? 'Acheteur · Solvabilité ' + userSession.solvencyScore + '/100' : 'Vendeur'})`, 0, "login");
    return sendJson(200, { success: true, user: userSession });
  }

  // ROUTE 18: GET /api/profiles (Liste complète des profils inscrits pour le Super Admin)
  if (route === '/profiles' && req.method === 'GET') {
    if (supabaseServerClient) {
      const { data, error } = await supabaseServerClient
        .from('profiles')
        .select('*')
        .order('created_at', { ascending: false });
      return error ? sendDbError() : sendJson(200, data);
    }
    return sendJson(200, []);
  }

  // ROUTE 18-B: GET /api/connections (Dernières connexions pour le Super Admin)
  if (route === '/connections' && req.method === 'GET') {
    if (supabaseServerClient) {
      const { data, error } = await supabaseServerClient
        .from('user_connections')
        .select('*')
        .order('connected_at', { ascending: false })
        .limit(100);
      return error ? sendDbError() : sendJson(200, data);
    }
    return sendJson(200, []);
  }

  // ROUTE 19: POST /api/profiles (Enregistrement ou mise à jour directe d'un profil)
  if (route === '/profiles' && req.method === 'POST') {
    const body = await parseBody();
    const phone = (body.phone || '').trim();
    if (!phone) return sendJson(400, { error: "Numéro de téléphone requis" });
    const userProfile = {
      phone: phone,
      firstName: (body.firstName || '').trim(),
      lastName: (body.lastName || '').trim(),
      name: `${body.firstName || ''} ${body.lastName || ''}`.trim(),
      role: body.role || 'buyer',
      shopName: body.shopName || '',
      garageName: body.garageName || '',
      organization: body.organization || body.shopName || body.garageName || '',
      hub: body.hub || body.location || 'Dakar',
      address: body.address || '',
      gps: body.gps || null,
      solvencyScore: Number(body.solvencyScore) || 98,
      solvencyStatus: body.solvencyStatus || (body.role === 'seller' ? 'Vendeur Certifié' : 'Solvable Vérifié')
    };

    const matchIdx = users.findIndex(u => u.phone === userProfile.phone && u.role === userProfile.role);
    if (matchIdx >= 0) {
      users[matchIdx] = { ...users[matchIdx], ...userProfile };
    } else {
      users.push(userProfile);
    }
    saveDataFile('users.json', users);

    syncUserProfileToSupabase({
      ...userProfile,
      email: (body.email || '').trim(),
      vendorCode: body.vendorCode,
      availableBalance: body.availableBalance,
      totalSales: body.totalSales
    }, req.headers && req.headers['user-agent']);
    return sendJson(200, { success: true, profile: userProfile });
  }

  // ROUTE 20-A: GET /api/notifications (Notifications pour acheteur OU vendeur depuis Supabase)
  if (route === '/notifications' && req.method === 'GET') {
    const role = (parsedUrl.query.role || '').toLowerCase();
    const phoneDigits = String(parsedUrl.query.phone || '').replace(/[^0-9]/g, '').slice(-9);
    const emailLow = String(parsedUrl.query.email || '').trim().toLowerCase();
    const vCode = String(parsedUrl.query.vendorCode || '').trim();

    let list = localNotifications;
    if (supabaseServerClient) {
      try {
        let q = supabaseServerClient.from('notifications').select('*').order('created_at', { ascending: false }).limit(100);
        if (role) q = q.eq('recipient_role', role);
        const { data, error } = await q;
        if (!error && Array.isArray(data)) list = data;
      } catch (e) {}
    }

    const filtered = list.filter(n => {
      if (role && n.recipient_role && n.recipient_role !== role) return false;
      if (role === 'seller') {
        const nPhone = String(n.recipient_phone || '').replace(/[^0-9]/g, '').slice(-9);
        if (vCode && n.vendor_code && n.vendor_code === vCode) return true;
        if (phoneDigits && nPhone && nPhone === phoneDigits) return true;
        return isAdmin && !vCode && !phoneDigits;
      }
      if (role === 'buyer') {
        const nPhone = String(n.recipient_phone || '').replace(/[^0-9]/g, '').slice(-9);
        const nEmail = String(n.recipient_email || '').trim().toLowerCase();
        if (phoneDigits && nPhone && nPhone === phoneDigits) return true;
        if (emailLow && nEmail && nEmail === emailLow) return true;
        return isAdmin && !phoneDigits && !emailLow;
      }
      return isAdmin;
    });

    return sendJson(200, filtered);
  }

  // ROUTE 20-B: POST /api/notifications/read (Marquer une ou toutes les notifications comme lues)
  if (route === '/notifications/read' && req.method === 'POST') {
    const body = await parseBody();
    if (supabaseServerClient) {
      try {
        if (body.id) {
          await supabaseServerClient.from('notifications').update({ is_read: true }).eq('id', body.id);
        } else if (Array.isArray(body.ids) && body.ids.length > 0) {
          await supabaseServerClient.from('notifications').update({ is_read: true }).in('id', body.ids);
        }
      } catch (e) {}
    }
    return sendJson(200, { success: true });
  }

  // ROUTE 20-C: POST /api/notifications (Enregistrement direct d'une notification + email Resend)
  if (route === '/notifications' && req.method === 'POST') {
    const body = await parseBody();
    const row = {
      order_id: body.orderId || "",
      recipient_role: body.recipientRole || "buyer",
      recipient_name: body.recipientName || "Client",
      recipient_phone: body.recipientPhone || "",
      recipient_email: body.recipientEmail || "",
      vendor_code: body.vendorCode || null,
      channel: body.channel || "sms",
      subject: body.subject || "Confirmation commande Difonsé",
      message: body.message || "",
      status: "SENT",
      is_read: false,
      created_at: new Date().toISOString()
    };

    if (supabaseServerClient) {
      try {
        await supabaseServerClient.from('notifications').insert([row]);
      } catch (e) {}
    }

    if (process.env.RESEND_API_KEY && row.recipient_email && (row.channel === 'email' || row.channel === 'both')) {
      try {
        await fetch('https://api.resend.com/emails', {
          method: 'POST',
          headers: { 'Authorization': `Bearer ${process.env.RESEND_API_KEY}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({
            from: process.env.RESEND_FROM || 'Difonsé <commandes@difonse.sn>',
            to: [row.recipient_email],
            subject: row.subject,
            text: row.message
          })
        });
      } catch (e) {}
    }

    logActivity("platform", row.recipient_name, "NOTIFICATION_SENT", `Notification ${row.recipient_role.toUpperCase()} (${row.channel.toUpperCase()}) envoyée pour ${row.order_id}`, 0, "mark_email_read");
    return sendJson(200, { success: true, notification: row });
  }

  // ROUTE 21: POST /api/admin/login (Authentification sécurisée Super Admin)
  if (route === '/admin/login' && req.method === 'POST') {
    const body = await parseBody();
    const expectedUser = (process.env.ADMIN_USERNAME || 'admin@difonse.sn').trim().toLowerCase();
    const expectedPass = process.env.ADMIN_PASSWORD || '';
    if (!expectedPass) {
      return sendJson(503, { success: false, error: "Connexion admin désactivée : la variable ADMIN_PASSWORD n'est pas configurée sur le serveur." });
    }
    const uIn = String(body.username || '').trim().toLowerCase();
    const pIn = String(body.password || '');

    if ((uIn === expectedUser || uIn === 'superadmin') && safeEqual(pIn, expectedPass)) {
      const token = createAdminToken();
      logActivity("platform", uIn, "ADMIN_LOGIN", `Connexion Super Admin authentifiée : ${uIn}`, 0, "admin_panel_settings");
      return sendJson(200, { success: true, token, admin: { username: expectedUser, role: 'SUPER_ADMIN' } });
    }
    return sendJson(401, { success: false, error: "Identifiant ou mot de passe Super Admin incorrect." });
  }

  // =========================================================================
  // MODULE RECHERCHE VOCALE DE PIÈCES & LEXIQUE (§2 - §7)
  // =========================================================================

  // ROUTE 22: POST /api/voice-search (Transcription + Extraction Lexicale + Recherche Catalogue + Journal)
  if (route === '/voice-search' && req.method === 'POST') {
    const startedAt = Date.now();
    const body = await parseBody();
    const buyerName = body.buyerName || 'Acheteur';
    const sessionId = body.sessionId || `vsess_${Date.now()}`;
    const durationMs = Math.min(20000, Math.max(0, Number(body.durationMs) || 0));

    logActivity("buyer", buyerName, "VOICE_SEARCH_STARTED", `Recherche vocale démarrée (${Math.round(durationMs / 1000)}s)`, 0, "mic");

    const { partTerms, vehicleModels, settings } = await loadLexiconDataset();
    const hints = buildAsrHints(partTerms, vehicleModels);

    // 1. Transcription via SpeechToTextProvider (§3)
    const asrRes = await SpeechToTextProvider.transcribe(body.audioBase64 || body.audioUrl || '', {
      hints,
      simulatedText: body.simulatedText || body.transcript || '',
      mimeType: body.mimeType || 'audio/webm',
      asrMode: body.asrMode || settings.asr_mode || ASR_MODE_DEFAULT
    });

    const transcript = String(asrRes.text || '').trim();

    // 2. Extraction des mots-clés (§4)
    const extraction = voiceEngine.extractVoiceCriteria(transcript, partTerms, vehicleModels, {
      thresholdHigh: Number(settings.threshold_high) || 0.85,
      thresholdMedium: Number(settings.threshold_medium) || 0.60
    });

    // Si aucun véhicule cité et véhicule par défaut dans « Mon garage » (§1)
    if (!extraction.vehicle.model && !extraction.vehicle.brand && body.defaultVehicle) {
      const defExt = voiceEngine.extractVoiceCriteria(String(body.defaultVehicle), [], vehicleModels);
      if (defExt.vehicle && (defExt.vehicle.brand || defExt.vehicle.model)) {
        extraction.vehicle.brand = defExt.vehicle.brand;
        extraction.vehicle.model = defExt.vehicle.model;
        if (!extraction.vehicle.year && defExt.vehicle.year) extraction.vehicle.year = defExt.vehicle.year;
        extraction.vehicle.fromGarage = true;
      }
    }

    // 3. Recherche catalogue existante (§2 étape 5 — Supabase source de vérité)
    let catalogProducts = products;
    if (supabaseServerClient) {
      try {
        const { data: supaProds, error: supaErr } = await supabaseServerClient.from('products').select('*').order('created_at', { ascending: false });
        if (!supaErr && Array.isArray(supaProds)) {
          catalogProducts = supaProds.map(p => ({
            id: p.id,
            name: p.name,
            oem: p.oem,
            vehicle: p.vehicle,
            compatibleCar: p.compatible_car || p.vehicle,
            category: p.category,
            condition: p.condition,
            conditionLabel: p.condition_label,
            bankPrice: p.bank_price,
            commission: p.commission,
            publicPrice: p.public_price,
            vendor: p.vendor,
            vendorId: p.vendor_id,
            vendorCode: p.vendor_code,
            vendorPhone: p.vendor_phone,
            hub: p.hub,
            stock: p.stock,
            image: p.image,
            partTermId: p.part_term_id,
            partTermCode: p.part_term_code,
            createdAt: p.created_at
          }));
        }
      } catch (e) {}
    }

    const matchedResults = extraction.decision !== 'FAILED'
      ? voiceEngine.filterCatalogByVoiceCriteria(catalogProducts, extraction, partTerms)
      : [];

    const latencyMs = Date.now() - startedAt;
    const voiceSearchId = `vs_${Date.now()}_${Math.floor(100 + Math.random() * 900)}`;
    const initialOutcome = extraction.decision === 'FAILED' ? 'ECHEC' : 'ABANDONNEE';

    const voiceRecord = {
      id: voiceSearchId,
      user_id: body.userId || null,
      session_id: sessionId,
      buyer_name: buyerName,
      buyer_phone: body.buyerPhone || null,
      audio_url: body.audioUrl || body.audioBase64 || null,
      duration_ms: durationMs,
      transcript: transcript,
      asr_provider: asrRes.provider || 'simulated',
      detected_part_term_id: extraction.part ? extraction.part.id : null,
      detected_part_label: extraction.part ? extraction.part.label : null,
      part_score: extraction.confidence || 0,
      detected_brand: extraction.vehicle.brand || null,
      detected_model: extraction.vehicle.model || null,
      detected_year: extraction.vehicle.year || null,
      vehicle_score: extraction.vehicle.score || 0,
      outcome: initialOutcome,
      final_part_term_id: null,
      final_part_label: null,
      clicked_part_id: null,
      unrecognized_tokens: (extraction.unrecognizedTokens || []).join(','),
      latency_ms: latencyMs,
      created_at: new Date().toISOString()
    };

    localVoiceSearches.unshift(voiceRecord);
    if (localVoiceSearches.length > 500) localVoiceSearches.pop();
    saveDataFile('voice_searches.json', localVoiceSearches);

    if (supabaseServerClient) {
      try {
        await supabaseServerClient.from('voice_searches').insert([voiceRecord]);
      } catch (e) {}
    }

    if (extraction.decision === 'FAILED') {
      logActivity("buyer", buyerName, "VOICE_SEARCH_FAILED", `Recherche vocale non reconnue : « ${transcript || '(audio vide)'} » (score: ${extraction.confidence})`, 0, "mic_off");
    } else {
      const vehStr = [extraction.vehicle.brand, extraction.vehicle.model, extraction.vehicle.year].filter(Boolean).join(' ');
      logActivity("buyer", buyerName, "VOICE_SEARCH_TRANSCRIBED", `Transcription : « ${transcript} » → ${extraction.part.label} (${Math.round(extraction.part.score * 100)}%)${vehStr ? ' · ' + vehStr : ''}`, 0, "graphic_eq");
    }

    return sendJson(200, {
      success: true,
      voiceSearchId,
      transcript,
      asrProvider: asrRes.provider,
      latencyMs,
      decision: extraction.decision,
      thresholds: extraction.thresholds,
      confidence: extraction.confidence,
      part: extraction.part,
      vehicle: extraction.vehicle,
      alternatives: extraction.alternatives,
      unrecognizedTokens: extraction.unrecognizedTokens,
      results: matchedResults
    });
  }

  // ROUTE 23: POST /api/voice-search/outcome (Confirmation, Correction, Clic résultat & Suggestion automatique)
  if (route === '/voice-search/outcome' && req.method === 'POST') {
    const body = await parseBody();
    const vsId = body.voiceSearchId || body.id;
    const outcome = String(body.outcome || 'CONFIRMEE').toUpperCase();
    const finalPartTermId = body.finalPartTermId || null;
    const finalPartLabel = body.finalPartLabel || null;
    const clickedPartId = body.clickedPartId || null;
    const buyerName = body.buyerName || 'Acheteur';

    let targetVs = localVoiceSearches.find(v => v.id === vsId) || null;
    if (targetVs) {
      targetVs.outcome = outcome;
      if (finalPartTermId) targetVs.final_part_term_id = finalPartTermId;
      if (finalPartLabel) targetVs.final_part_label = finalPartLabel;
      if (clickedPartId) targetVs.clicked_part_id = clickedPartId;
      saveDataFile('voice_searches.json', localVoiceSearches);
    }

    let suggestedVariant = null;
    if (supabaseServerClient && vsId) {
      try {
        const patch = { outcome };
        if (finalPartTermId) patch.final_part_term_id = finalPartTermId;
        if (finalPartLabel) patch.final_part_label = finalPartLabel;
        if (clickedPartId) patch.clicked_part_id = clickedPartId;
        await supabaseServerClient.from('voice_searches').update(patch).eq('id', vsId);

        if (!targetVs) {
          const { data: dbVs } = await supabaseServerClient.from('voice_searches').select('*').eq('id', vsId).maybeSingle();
          if (dbVs) targetVs = dbVs;
        }

        // Incrémenter les hits sur la variante utilisée si confirmée
        if (outcome === 'CONFIRMEE' && body.matchedVariantId) {
          const { data: vRow } = await supabaseServerClient.from('part_term_variants').select('hits').eq('id', body.matchedVariantId).maybeSingle();
          if (vRow) {
            await supabaseServerClient.from('part_term_variants').update({ hits: (Number(vRow.hits) || 0) + 1 }).eq('id', body.matchedVariantId);
          }
        }

        // §5.3 & §8 #5 : Suggestion automatique quand l'acheteur corrige la pièce proposée
        if (outcome === 'CORRIGEE' && finalPartTermId) {
          let phrase = String(body.suggestedPhrase || '').trim();
          if (!phrase && targetVs) {
            const rawUnrec = targetVs.unrecognized_tokens;
            const unrec = Array.isArray(rawUnrec)
              ? rawUnrec
              : (typeof rawUnrec === 'string' && rawUnrec.trim() ? rawUnrec.split(',').map(s => s.trim()).filter(Boolean) : []);
            phrase = unrec.length > 0 ? unrec.join(' ') : String(targetVs.transcript || '').trim();
          }
          const normPhrase = voiceEngine.normalizeVoiceText(phrase);
          if (normPhrase && normPhrase.length >= 2) {
            const { data: existingVars } = await supabaseServerClient
              .from('part_term_variants')
              .select('id')
              .eq('part_term_id', finalPartTermId)
              .eq('normalized', normPhrase);
            if (!existingVars || existingVars.length === 0) {
              const { data: inserted } = await supabaseServerClient.from('part_term_variants').insert([{
                part_term_id: finalPartTermId,
                text: phrase,
                normalized: normPhrase,
                source: 'APPRIS',
                language: 'AUTRE',
                status: 'A_VALIDER',
                hits: 0
              }]).select().single();
              suggestedVariant = inserted || { text: phrase, normalized: normPhrase, status: 'A_VALIDER' };
              logActivity("platform", buyerName, "LEXICON_VARIANT_SUGGESTED", `Nouvelle variante suggérée pour « ${finalPartLabel || finalPartTermId} » : « ${phrase} » (à valider)`, 0, "auto_fix_high");
            }
          }
        }
      } catch (e) {}
    }

    if (outcome === 'CONFIRMEE') {
      logActivity("buyer", buyerName, "VOICE_SEARCH_CONFIRMED", `Recherche vocale confirmée : ${finalPartLabel || (targetVs && targetVs.detected_part_label) || 'Pièce'}`, 0, "check_circle");
    } else if (outcome === 'CORRIGEE') {
      logActivity("buyer", buyerName, "VOICE_SEARCH_CORRECTED", `Correction acheteur : « ${(targetVs && targetVs.detected_part_label) || 'Non reconnu'} » → « ${finalPartLabel || finalPartTermId} »`, 0, "edit_note");
    }

    return sendJson(200, { success: true, outcome, suggestedVariant });
  }

  // ROUTE 24: GET & POST /api/voice-demands (§1 étape 6 & §7)
  if (route === '/voice-demands' && req.method === 'GET') {
    if (supabaseServerClient) {
      try {
        const { data, error } = await supabaseServerClient
          .from('voice_demands')
          .select('*')
          .order('created_at', { ascending: false })
          .limit(100);
        if (!error && Array.isArray(data)) return sendJson(200, data);
      } catch (e) {}
    }
    return sendJson(200, localVoiceDemands);
  }

  if (route === '/voice-demands' && req.method === 'POST') {
    const body = await parseBody();
    const demand = {
      id: `vdem_${Date.now()}_${Math.floor(100 + Math.random() * 900)}`,
      voice_search_id: body.voiceSearchId || null,
      buyer_name: body.buyerName || 'Acheteur Difonsé',
      buyer_phone: body.buyerPhone || '',
      vehicle_label: body.vehicleText || body.vehicleLabel || '',
      part_label: body.partNotes || body.partLabel || '',
      year_label: body.yearLabel || '',
      transcript: body.transcript || '',
      audio_url: body.audioUrl || body.audioBase64 || null,
      status: 'OUVERTE',
      created_at: new Date().toISOString()
    };

    localVoiceDemands.unshift(demand);
    saveDataFile('voice_demands.json', localVoiceDemands);

    if (supabaseServerClient) {
      try {
        await supabaseServerClient.from('voice_demands').insert([demand]);
        if (demand.voice_search_id) {
          await supabaseServerClient.from('voice_searches').update({ outcome: 'DEMANDE_PUBLIEE' }).eq('id', demand.voice_search_id);
        }
      } catch (e) {}
    }

    logActivity("buyer", demand.buyer_name, "VOICE_DEMAND_PUBLISHED", `Demande publiée avec message vocal (${demand.vehicle_label || 'Véhicule non précisé'}) : « ${demand.transcript || demand.part_label || 'Audio joint'} »`, 0, "campaign");
    return sendJson(200, { success: true, demand });
  }

  // ROUTE 25: GET /api/lexicon (Liste complète des PartTerm, variantes et véhicules)
  if (route === '/lexicon' && req.method === 'GET') {
    const { partTerms, vehicleModels, settings } = await loadLexiconDataset();
    return sendJson(200, { partTerms, vehicleModels, settings });
  }

  // ROUTE 26: POST /api/lexicon/term (Créer / modifier / activer-désactiver un PartTerm)
  if (route === '/lexicon/term' && req.method === 'POST') {
    const body = await parseBody();
    const action = body.action || 'upsert';
    let saved = null;

    if (supabaseServerClient) {
      try {
        if (action === 'toggle' && body.id) {
          const { data } = await supabaseServerClient.from('part_terms').update({ is_active: !!body.isActive }).eq('id', body.id).select().single();
          saved = data;
        } else {
          const code = String(body.code || `P${Math.floor(101 + Math.random() * 899)}`).trim().toUpperCase();
          const canonicalName = String(body.canonicalName || '').trim();
          const categoryId = String(body.categoryId || 'divers').trim();
          if (!canonicalName) return sendJson(400, { error: "Nom canonique requis." });
          const payload = {
            code,
            category_id: categoryId,
            canonical_name: canonicalName,
            is_active: body.isActive !== false
          };
          if (body.id) {
            const { data } = await supabaseServerClient.from('part_terms').update(payload).eq('id', body.id).select().single();
            saved = data;
          } else {
            const { data } = await supabaseServerClient.from('part_terms').upsert([payload], { onConflict: 'code' }).select().single();
            saved = data;
            if (saved && saved.id) {
              const norm = voiceEngine.normalizeVoiceText(canonicalName);
              await supabaseServerClient.from('part_term_variants').insert([{
                part_term_id: saved.id,
                text: canonicalName,
                normalized: norm,
                source: 'ADMIN',
                language: 'FR',
                status: 'VALIDEE',
                hits: 0
              }]);
            }
          }
        }
      } catch (e) {}
    }

    logActivity("platform", "Super Admin", "ADMIN_LEXICON_UPDATED", `Lexique mis à jour (${action}) : ${body.canonicalName || body.code || body.id}`, 0, "menu_book");
    return sendJson(200, { success: true, term: saved });
  }

  // ROUTE 27: POST /api/lexicon/variant (Ajouter, valider, rejeter, supprimer une variante)
  if (route === '/lexicon/variant' && req.method === 'POST') {
    const body = await parseBody();
    const action = body.action || 'create';
    let saved = null;

    if (supabaseServerClient) {
      try {
        if (action === 'validate' && body.id) {
          const { data } = await supabaseServerClient
            .from('part_term_variants')
            .update({ status: 'VALIDEE' })
            .eq('id', body.id)
            .select()
            .single();
          saved = data;
          logActivity("platform", "Super Admin", "LEXICON_VARIANT_VALIDATED", `Variante validée : « ${(saved && saved.text) || body.id} »`, 0, "verified");
        } else if (action === 'reject' && body.id) {
          const { data } = await supabaseServerClient
            .from('part_term_variants')
            .update({ status: 'DESACTIVEE' })
            .eq('id', body.id)
            .select()
            .single();
          saved = data;
          logActivity("platform", "Super Admin", "ADMIN_LEXICON_UPDATED", `Variante désactivée : « ${(saved && saved.text) || body.id} »`, 0, "block");
        } else if (action === 'delete' && body.id) {
          await supabaseServerClient.from('part_term_variants').delete().eq('id', body.id);
          logActivity("platform", "Super Admin", "ADMIN_LEXICON_UPDATED", `Variante supprimée (${body.id})`, 0, "delete");
        } else {
          const text = String(body.text || '').trim();
          const norm = voiceEngine.normalizeVoiceText(text);
          if (!body.partTermId || !text || !norm) return sendJson(400, { error: "Pièce et texte de variante requis." });
          const { data } = await supabaseServerClient.from('part_term_variants').insert([{
            part_term_id: body.partTermId,
            text,
            normalized: norm,
            source: body.source || 'ADMIN',
            language: body.language || 'FR',
            status: body.status || 'VALIDEE',
            hits: 0
          }]).select().single();
          saved = data;
          logActivity("platform", "Super Admin", "ADMIN_LEXICON_UPDATED", `Nouvelle variante ajoutée : « ${text} » (${body.language || 'FR'})`, 0, "add_circle");
        }
      } catch (e) {}
    }

    return sendJson(200, { success: true, variant: saved });
  }

  // ROUTE 28: GET /api/lexicon/export-csv (§5.3 Export CSV format officiel id;categorie;nom_canonique;synonymes_et_variantes)
  if (route === '/lexicon/export-csv' && req.method === 'GET') {
    const { partTerms } = await loadLexiconDataset();
    const lines = ['id;categorie;nom_canonique;synonymes_et_variantes'];
    partTerms.forEach(t => {
      const vars = (t.variants || []).filter(v => (v.status || 'VALIDEE') === 'VALIDEE');
      const syn = vars.map(v => v.text).join('|');
      lines.push(`${t.code};${t.category_id || ''};${t.canonical_name || ''};${syn}`);
    });
    res.statusCode = 200;
    res.setHeader('Content-Type', 'text/csv; charset=utf-8');
    res.setHeader('Content-Disposition', 'attachment; filename="difonse-lexique-pieces-v1.csv"');
    return res.end(lines.join('\n'));
  }

  // ROUTE 29: POST /api/lexicon/import-csv (§5.3 Import CSV format ; et | — supporte 4 colonnes officielles ou 6 colonnes)
  if (route === '/lexicon/import-csv' && req.method === 'POST') {
    const body = await parseBody();
    const csvText = String(body.csv || '').trim();
    if (!csvText) return sendJson(400, { error: "Contenu CSV vide." });

    const lines = csvText.split(/\r?\n/).filter(l => {
      const low = l.trim().toLowerCase();
      return low && !low.startsWith('code;') && !low.startsWith('id;');
    });
    let termsImported = 0;
    let variantsImported = 0;

    if (supabaseServerClient) {
      for (const line of lines) {
        const cols = line.split(';');
        if (cols.length < 3) continue;
        const code = cols[0].trim();
        const cat = cols[1].trim();
        const canonical = cols[2].trim();
        if (!code || !canonical) continue;

        try {
          const { data: termRow } = await supabaseServerClient
            .from('part_terms')
            .upsert([{ code, category_id: cat, canonical_name: canonical, is_active: true }], { onConflict: 'code' })
            .select()
            .single();
          if (!termRow) continue;
          termsImported++;

          const langCols = [
            { lang: 'FR', raw: cols[3] || '' },
            { lang: 'WO', raw: cols[4] || '' },
            { lang: 'AUTRE', raw: cols[5] || '' }
          ];
          const toInsert = [];
          langCols.forEach(lc => {
            lc.raw.split('|').map(s => s.trim()).filter(Boolean).forEach(txt => {
              const norm = voiceEngine.normalizeVoiceText(txt);
              if (norm) {
                toInsert.push({
                  part_term_id: termRow.id,
                  text: txt,
                  normalized: norm,
                  source: 'ADMIN',
                  language: lc.lang,
                  status: 'VALIDEE',
                  hits: 0
                });
              }
            });
          });
          if (toInsert.length > 0) {
            await supabaseServerClient.from('part_term_variants').insert(toInsert);
            variantsImported += toInsert.length;
          }
        } catch (e) {}
      }
    }

    logActivity("platform", "Super Admin", "ADMIN_LEXICON_UPDATED", `Import CSV lexique : ${termsImported} pièces, ${variantsImported} variantes`, 0, "upload_file");
    return sendJson(200, { success: true, termsImported, variantsImported });
  }

  // ROUTE 30: GET /api/voice-analytics (§6.3 KPIs, historique, échecs & top 20 mots non reconnus)
  if (route === '/voice-analytics' && req.method === 'GET') {
    let searches = localVoiceSearches;
    let demands = localVoiceDemands;
    let settings = localVoiceSettings;

    if (supabaseServerClient) {
      try {
        const [sRes, dRes, setRes] = await Promise.all([
          supabaseServerClient.from('voice_searches').select('*').order('created_at', { ascending: false }).limit(200),
          supabaseServerClient.from('voice_demands').select('*').order('created_at', { ascending: false }).limit(100),
          supabaseServerClient.from('voice_settings').select('*').eq('id', 'default').maybeSingle()
        ]);
        if (!sRes.error && Array.isArray(sRes.data)) searches = sRes.data;
        if (!dRes.error && Array.isArray(dRes.data)) demands = dRes.data;
        if (!setRes.error && setRes.data) settings = setRes.data;
      } catch (e) {}
    }

    const total = searches.length;
    const confirmedCount = searches.filter(s => s.outcome === 'CONFIRMEE').length;
    const correctedCount = searches.filter(s => s.outcome === 'CORRIGEE').length;
    const failedCount = searches.filter(s => s.outcome === 'ECHEC' || s.outcome === 'DEMANDE_PUBLIEE').length;
    const avgLatencyMs = total > 0 ? Math.round(searches.reduce((acc, s) => acc + (Number(s.latency_ms) || 0), 0) / total) : 0;

    // Top 20 mots non reconnus des 7 derniers jours (§6.3)
    const sevenDaysAgo = Date.now() - 7 * 24 * 60 * 60 * 1000;
    const tokenCounts = new Map();
    searches.forEach(s => {
      const ts = new Date(s.created_at || 0).getTime();
      const rawToks = s.unrecognized_tokens;
      const toks = Array.isArray(rawToks)
        ? rawToks
        : (typeof rawToks === 'string' && rawToks.trim() ? rawToks.split(',').map(t => t.trim()).filter(Boolean) : []);
      if (ts >= sevenDaysAgo && toks.length > 0) {
        toks.forEach(tok => {
          const clean = String(tok || '').trim().toLowerCase();
          if (clean.length >= 3) {
            tokenCounts.set(clean, (tokenCounts.get(clean) || 0) + 1);
          }
        });
      }
    });
    const topUnrecognized = Array.from(tokenCounts.entries())
      .sort((a, b) => b[1] - a[1])
      .slice(0, 20)
      .map(([word, count]) => ({ word, count }));

    return sendJson(200, {
      kpis: {
        total,
        confirmedCount,
        correctedCount,
        failedCount,
        successRate: total > 0 ? Math.round((confirmedCount / total) * 100) : 0,
        correctionRate: total > 0 ? Math.round((correctedCount / total) * 100) : 0,
        failureRate: total > 0 ? Math.round((failedCount / total) * 100) : 0,
        avgLatencyMs,
        demandsCount: demands.length
      },
      settings,
      searches,
      demands,
      topUnrecognized
    });
  }

  // ROUTE 31: POST /api/voice-settings (§4.3 & §7 Paramètres seuils + rétention audio)
  if (route === '/voice-settings' && req.method === 'POST') {
    const body = await parseBody();
    const updated = {
      id: 'default',
      threshold_high: Math.min(0.99, Math.max(0.50, Number(body.threshold_high ?? body.thresholdHigh ?? 0.85))),
      threshold_medium: Math.min(0.95, Math.max(0.20, Number(body.threshold_medium ?? body.thresholdMedium ?? 0.60))),
      audio_retention_days: Math.min(365, Math.max(1, Number(body.audio_retention_days ?? body.audioRetentionDays ?? 90))),
      asr_mode: String(body.asr_mode || body.asrMode || 'simulated'),
      updated_at: new Date().toISOString()
    };
    localVoiceSettings = updated;
    saveDataFile('voice_settings.json', updated);

    if (supabaseServerClient) {
      try {
        await supabaseServerClient.from('voice_settings').upsert([updated], { onConflict: 'id' });
      } catch (e) {}
    }

    logActivity("platform", "Super Admin", "ADMIN_LEXICON_UPDATED", `Paramètres vocaux mis à jour (Seuils: ${updated.threshold_high}/${updated.threshold_medium}, Rétention: ${updated.audio_retention_days}j, ASR: ${updated.asr_mode})`, 0, "tune");
    return sendJson(200, { success: true, settings: updated });
  }

  // 404 Route non trouvée
  return sendJson(404, { error: `Route API introuvable: ${pathname}` });
};
