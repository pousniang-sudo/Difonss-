(function (root, factory) {
  if (typeof module === 'object' && module.exports) {
    module.exports = factory();
  } else {
    root.DifonseVoiceEngine = factory();
  }
}(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  const FRENCH_STOPWORDS = new Set([
    'le', 'la', 'les', 'l', 'de', 'du', 'des', 'd', 'un', 'une', 'pour',
    'mon', 'ma', 'mes', 'ton', 'ta', 'tes', 'son', 'sa', 'ses', 'notre', 'votre',
    'sur', 'avec', 'dans', 'au', 'aux', 'en', 'et', 'ou', 'a', 'je', 'j', 'tu',
    'il', 'elle', 'on', 'nous', 'vous', 'veux', 'voudrais', 'cherche', 'besoin',
    'faut', 'me', 'moi', 'svp', 'sil', 'plait', 'merci', 'bonjour', 'bonsoir',
    'salut', 'voiture', 'vehicule', 'auto', 'piece', 'pieces', 'avant', 'arriere',
    'gauche', 'droit', 'droite', 'cote', 'cotes', 'est', 'ce', 'que', 'qui', 'y'
  ]);

  const WOLOF_FILLERS = new Set([
    'dama', 'soxla', 'sokhla', 'sohla', 'begg', 'beug', 'bugg', 'naa', 'ci', 'bi', 'yi', 'gi', 'ji', 'mi', 'si', 'wi',
    'bu', 'yu', 'gu', 'ju', 'mu', 'su', 'wu', 'sama', 'sa', 'ak', 'ngir', 'ndax', 'am', 'ngen', 'benn', 'nyaar', 'salam',
    'malekum', 'assalamu', 'alaykum', 'nanga', 'def', 'maa', 'ngi', 'wut', 'di', 'oto', 'woto', 'dafa', 'toj', 'dee',
    'jeex', 'jex', 'baxul', 'baaxul', 'laa', 'la', 'ma', 'ko', 'amna', 'fii', 'waaw', 'waw', 'jox', 'may', 'maay', 'damay'
  ]);

  const FRENCH_UNITS = {
    zero: 0, un: 1, une: 1, deux: 2, trois: 3, quatre: 4, cinq: 5, six: 6,
    sept: 7, huit: 8, neuf: 9, dix: 10, onze: 11, douze: 12, treize: 13,
    quatorze: 14, quinze: 15, seize: 16, dixsept: 17, dixhuit: 18, dixneuf: 19
  };

  const FRENCH_TENS = {
    vingt: 20, trente: 30, quarante: 40, cinquante: 50,
    soixante: 60, septante: 70, huitante: 80, nonante: 90
  };

  function stripDiacritics(str) {
    return String(str || '')
      .toLowerCase()
      .replace(/ŋ/g, 'n')
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '');
  }

  // Convertit les années prononcées en français ET en wolof (« deux mille dix » / « ñaari junni ak fukk » -> 2010)
  function convertSpokenFrenchYears(text) {
    let s = stripDiacritics(text)
      .replace(/['’\-]/g, ' ')
      .replace(/[^a-z0-9\s]/g, ' ')
      .replace(/\s+/g, ' ')
      .trim();

    // Conversion rapide des années parlées en wolof (ñaari junni = 2000)
    const wolofYearPhrases = [
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+(naar|nyaar|niar)\s+fukk\s+ak\s+juroom\s+benn\b/g, '2026'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+(naar|nyaar|niar)\s+fukk\s+ak\s+juroom\b/g, '2025'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+(naar|nyaar|niar)\s+fukk\s+ak\s+(neent|nyeent)\b/g, '2024'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+(naar|nyaar|niar)\s+fukk\s+ak\s+(nett|nyett)\b/g, '2023'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+(naar|nyaar|niar)\s+fukk\s+ak\s+(naar|nyaar)\b/g, '2022'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+(naar|nyaar|niar)\s+fukk\s+ak\s+benn\b/g, '2021'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+(naar|nyaar|niar)\s+fukk\b/g, '2020'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\s+ak\s+juroom\s+(neent|nyeent)\b/g, '2019'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\s+ak\s+juroom\s+(nett|nyett)\b/g, '2018'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\s+ak\s+juroom\s+(naar|nyaar)\b/g, '2017'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\s+ak\s+juroom\s+benn\b/g, '2016'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\s+ak\s+juroom\b/g, '2015'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\s+ak\s+(neent|nyeent)\b/g, '2014'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\s+ak\s+(nett|nyett)\b/g, '2013'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\s+ak\s+(naar|nyaar)\b/g, '2012'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\s+ak\s+benn\b/g, '2011'],
      [/\b(naari|nyaari|niari)\s+(junni|diouni|djouni)\s+ak\s+fukk\b/g, '2010']
    ];
    for (const [re, yr] of wolofYearPhrases) {
      s = s.replace(re, yr);
    }

    function parseUnder100(tokens) {
      if (!tokens || tokens.length === 0) return null;
      let total = 0;
      let i = 0;
      while (i < tokens.length) {
        const t = tokens[i];
        if (t === 'et') { i++; continue; }
        if (t === 'quatre' && tokens[i + 1] === 'vingt' || t === 'quatre' && tokens[i + 1] === 'vingts') {
          total += 80;
          i += 2;
          continue;
        }
        if (t === 'dix' && (tokens[i + 1] === 'sept' || tokens[i + 1] === 'huit' || tokens[i + 1] === 'neuf')) {
          total += 10 + FRENCH_UNITS[tokens[i + 1]];
          i += 2;
          continue;
        }
        if (FRENCH_TENS[t] !== undefined) {
          total += FRENCH_TENS[t];
          i++;
          continue;
        }
        if (FRENCH_UNITS[t] !== undefined) {
          total += FRENCH_UNITS[t];
          i++;
          continue;
        }
        return null;
      }
      return total;
    }

    const words = s.split(' ');
    const out = [];
    let i = 0;
    while (i < words.length) {
      // Pattern 1 : "deux mille [0..30]"
      if (words[i] === 'deux' && (words[i + 1] === 'mille' || words[i + 1] === 'mil')) {
        let consumed = 2;
        let subVal = 0;
        for (let len = 4; len >= 1; len--) {
          if (i + 2 + len <= words.length) {
            const candidate = parseUnder100(words.slice(i + 2, i + 2 + len));
            if (candidate !== null && candidate <= 35) {
              subVal = candidate;
              consumed = 2 + len;
              break;
            }
          }
        }
        out.push(String(2000 + subVal));
        i += consumed;
        continue;
      }
      // Pattern 2 : "mille neuf cent [50..99]"
      if ((words[i] === 'mille' || words[i] === 'mil') && words[i + 1] === 'neuf' && (words[i + 2] === 'cent' || words[i + 2] === 'cents')) {
        let consumed = 3;
        let subVal = 0;
        for (let len = 5; len >= 1; len--) {
          if (i + 3 + len <= words.length) {
            const candidate = parseUnder100(words.slice(i + 3, i + 3 + len));
            if (candidate !== null && candidate <= 99) {
              subVal = candidate;
              consumed = 3 + len;
              break;
            }
          }
        }
        out.push(String(1900 + subVal));
        i += consumed;
        continue;
      }
      out.push(words[i]);
      i++;
    }
    return out.join(' ');
  }

  // §4.1 Normalisation complète
  function normalizeVoiceText(text) {
    const withYears = convertSpokenFrenchYears(text);
    return withYears
      .replace(/['’\-]/g, ' ')
      .replace(/[^a-z0-9\s]/g, ' ')
      .replace(/\s+/g, ' ')
      .trim();
  }

  function stripFrenchStopwords(normalizedText) {
    return String(normalizedText || '')
      .split(' ')
      .filter(w => w && !FRENCH_STOPWORDS.has(w) && !WOLOF_FILLERS.has(w))
      .join(' ')
      .trim();
  }

  // §4.2 Algorithme phonétique adapté au français & au wolof (Phonex FR-WO)
  function frenchPhonex(text) {
    let s = stripDiacritics(text)
      .replace(/[^a-z0-9\s]/g, ' ')
      .replace(/\s+/g, ' ')
      .trim();
    if (!s) return '';

    return s.split(' ').map(w => {
      if (/^\d+$/.test(w)) return w;
      let p = w
        .replace(/kh/g, 'k')
        .replace(/x/g, 'k')
        .replace(/ph/g, 'f')
        .replace(/qu/g, 'k')
        .replace(/gu([eiy])/g, 'g$1')
        .replace(/c([eiy])/g, 's$1')
        .replace(/c/g, 'k')
        .replace(/ch|sh/g, 'X')
        .replace(/eau|au/g, 'o')
        .replace(/ou/g, 'u')
        .replace(/ai|ei|er$|et$/g, 'e')
        .replace(/an|am|en|em/g, 'A')
        .replace(/on|om/g, 'O')
        .replace(/in|im|ain|ein|yn|ym/g, 'I')
        .replace(/ng$/g, 'n')
        .replace(/y/g, 'i')
        .replace(/w/g, 'v')
        .replace(/z/g, 's')
        .replace(/h/g, '')
        .replace(/(.)\1+/g, '$1');
      if (p.length > 3) {
        p = p.replace(/[estxd]$/, '');
      }
      return p;
    }).join(' ');
  }

  // Distance de Levenshtein normalisée (0..1)
  function levenshteinSimilarity(a, b) {
    if (!a || !b) return 0;
    if (a === b) return 1;
    const m = a.length;
    const n = b.length;
    const maxLen = Math.max(m, n);
    if (maxLen === 0) return 1;
    if (Math.abs(m - n) / maxLen > 0.65) return 0;

    let prev = new Array(n + 1);
    let curr = new Array(n + 1);
    for (let j = 0; j <= n; j++) prev[j] = j;

    for (let i = 1; i <= m; i++) {
      curr[0] = i;
      const ca = a.charCodeAt(i - 1);
      for (let j = 1; j <= n; j++) {
        const cost = ca === b.charCodeAt(j - 1) ? 0 : 1;
        curr[j] = Math.min(
          prev[j] + 1,
          curr[j - 1] + 1,
          prev[j - 1] + cost
        );
      }
      const tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return Math.max(0, 1 - prev[n] / maxLen);
  }

  // Similarité par trigrammes (équivalent pg_trgm)
  function trigramSimilarity(a, b) {
    if (!a || !b) return 0;
    if (a === b) return 1;
    const makeTri = (s) => {
      const padded = `  ${s} `;
      const set = new Set();
      for (let i = 0; i <= padded.length - 3; i++) {
        set.add(padded.slice(i, i + 3));
      }
      return set;
    };
    const ta = makeTri(a);
    const tb = makeTri(b);
    let inter = 0;
    ta.forEach(t => { if (tb.has(t)) inter++; });
    return (2 * inter) / (ta.size + tb.size);
  }

  // Génère les n-grammes (1..5 mots) d'un texte normalisé
  function buildNgrams(words, maxN) {
    const out = [];
    for (let len = 1; len <= Math.min(maxN, words.length); len++) {
      for (let i = 0; i <= words.length - len; i++) {
        out.push({
          text: words.slice(i, i + len).join(' '),
          wordCount: len,
          start: i,
          end: i + len
        });
      }
    }
    return out;
  }

  function hasWholePhrase(haystack, needle) {
    if (!haystack || !needle) return false;
    return (` ${haystack} `).includes(` ${needle} `);
  }

  // Score d'une variante par rapport au texte normalisé (full + sans stopwords)
  function scoreVariantAgainstText(variantNorm, variantNoStop, fullNorm, noStopNorm, fullNgrams, noStopNgrams) {
    if (!variantNorm) return 0;

    // 1. Correspondance exacte -> score 1.0
    if (hasWholePhrase(fullNorm, variantNorm) || (variantNoStop && variantNoStop.length >= 3 && hasWholePhrase(noStopNorm, variantNoStop))) {
      return 1.0;
    }

    const vWords = variantNorm.split(' ').filter(Boolean);
    const vNoStopWords = variantNoStop ? variantNoStop.split(' ').filter(Boolean) : vWords;
    const targetPhrase = variantNoStop || variantNorm;
    // Les sigles / mots très courts (<= 3 caractères, ex: bva, abs, egr, fap, ecu, led) exigent une correspondance exacte
    if (targetPhrase.length <= 3) return 0;
    const targetPhon = frenchPhonex(targetPhrase);

    // 2. Correspondance approchée sur les n-grammes de taille comparable
    let bestApprox = 0;
    const candidateLists = [fullNgrams, noStopNgrams];

    for (const list of candidateLists) {
      for (const ng of list) {
        if (ng.text.length <= 3) continue;
        if (Math.abs(ng.wordCount - vNoStopWords.length) > 1 && Math.abs(ng.wordCount - vWords.length) > 1) {
          continue;
        }
        const lev = levenshteinSimilarity(ng.text, targetPhrase);
        if (targetPhrase.length <= 5 && lev < 0.75) continue;
        const tri = trigramSimilarity(ng.text, targetPhrase);
        let combined = Math.max(lev, 0.55 * lev + 0.45 * tri);

        // 3. Bonus phonétique français (ex. amortiseur -> amortisseur, corola -> corolla)
        if (combined >= 0.52) {
          const ngPhon = frenchPhonex(ng.text);
          if (ngPhon && targetPhon) {
            if (ngPhon === targetPhon) {
              combined = Math.min(0.96, Math.max(combined + 0.14, 0.88));
            } else {
              const pSim = levenshteinSimilarity(ngPhon, targetPhon);
              if (pSim >= 0.82) {
                combined = Math.min(0.94, combined + 0.08);
              }
            }
          }
        }
        if (combined > bestApprox) bestApprox = combined;
      }
    }

    return Number(bestApprox.toFixed(4));
  }

  // §4 Extraction principale : pièce + marque + modèle + année + alternatives + mots non reconnus
  function extractVoiceCriteria(rawTranscript, lexiconTerms, vehicleModels, options = {}) {
    const thresholdHigh = Number(options.thresholdHigh) || 0.85;
    const thresholdMedium = Number(options.thresholdMedium) || 0.60;

    const fullNorm = normalizeVoiceText(rawTranscript);
    const noStopNorm = stripFrenchStopwords(fullNorm);
    const fullWords = fullNorm ? fullNorm.split(' ').filter(Boolean) : [];
    const noStopWords = noStopNorm ? noStopNorm.split(' ').filter(Boolean) : [];

    const fullNgrams = buildNgrams(fullWords, 5);
    const noStopNgrams = buildNgrams(noStopWords, 5);

    // 1. Extraction de l'année (4 chiffres entre 1980 et 2030)
    let detectedYear = null;
    const yearMatch = fullNorm.match(/\b(19[89]\d|20[0-2]\d|2030)\b/);
    if (yearMatch) {
      detectedYear = parseInt(yearMatch[1], 10);
    }

    // 2. Extraction du véhicule (marque + modèle)
    let bestVehicle = { brand: null, model: null, year: detectedYear, score: 0, matchedText: '' };
    const vehicles = Array.isArray(vehicleModels) ? vehicleModels : [];

    for (const vm of vehicles) {
      if (vm.is_active === false || vm.isActive === false) continue;
      const brand = vm.brand || '';
      const model = vm.model || '';
      const rawVars = typeof vm.variants === 'string'
        ? vm.variants.split('|').map(s => s.trim()).filter(Boolean)
        : (Array.isArray(vm.variants) ? vm.variants : []);
      const allVars = [`${brand} ${model}`.trim(), model, ...rawVars];

      for (const v of allVars) {
        const vn = normalizeVoiceText(v);
        if (!vn || vn.length < 2) continue;
        // Éviter les faux positifs sur les nombres courts (ex: "406" doit être exact)
        let sc = 0;
        if (/^\d{2,4}$/.test(vn)) {
          sc = hasWholePhrase(fullNorm, vn) ? 1.0 : 0;
        } else {
          sc = scoreVariantAgainstText(vn, vn, fullNorm, noStopNorm, fullNgrams, noStopNgrams);
        }

        // Préférer la correspondance la plus longue en cas d'égalité
        const rank = sc + (vn.split(' ').length * 0.005);
        const bestRank = bestVehicle.score + ((bestVehicle.matchedText ? bestVehicle.matchedText.split(' ').length : 0) * 0.005);
        if (sc >= 0.72 && rank > bestRank) {
          bestVehicle = {
            brand: brand,
            model: model,
            year: detectedYear,
            score: Number(Math.min(1, sc).toFixed(2)),
            matchedText: vn
          };
        }
      }
    }

    // 3. Extraction de la pièce dans le lexique (PartTerm + PartTermVariant VALIDEE)
    const termMatches = [];
    const terms = Array.isArray(lexiconTerms) ? lexiconTerms : [];

    for (const term of terms) {
      if (term.is_active === false || term.isActive === false) continue;
      const canonical = term.canonical_name || term.canonicalName || '';
      const variants = Array.isArray(term.variants) ? term.variants : [];

      let bestScore = 0;
      let bestVariant = null;
      let bestWordLen = 0;
      let bestCharLen = 0;

      // Construire la liste des variantes validées (+ nom canonique)
      const candidates = [
        { id: null, text: canonical, normalized: normalizeVoiceText(canonical), status: 'VALIDEE' },
        ...variants.filter(v => (v.status || 'VALIDEE') === 'VALIDEE')
      ];

      for (const v of candidates) {
        const vNorm = v.normalized || normalizeVoiceText(v.text);
        if (!vNorm || vNorm.length < 2) continue;
        const vNoStop = stripFrenchStopwords(vNorm);
        const sc = scoreVariantAgainstText(vNorm, vNoStop, fullNorm, noStopNorm, fullNgrams, noStopNgrams);
        const wLen = vNorm.split(' ').filter(Boolean).length;
        const cLen = vNorm.length;

        // §4.2 : on privilégie la variante la plus longue trouvée (« disque d'embrayage » plutôt que « disque »)
        const isBetter =
          (sc > bestScore + 0.015) ||
          (Math.abs(sc - bestScore) <= 0.015 && (wLen > bestWordLen || (wLen === bestWordLen && cLen > bestCharLen)));

        if (sc > 0 && isBetter) {
          bestScore = sc;
          bestVariant = v;
          bestWordLen = wLen;
          bestCharLen = cLen;
        }
      }

      if (bestScore >= 0.45) {
        termMatches.push({
          id: term.id,
          code: term.code,
          categoryId: term.category_id || term.categoryId || '',
          label: canonical,
          score: Number(Math.min(1, bestScore).toFixed(2)),
          matchedVariantId: bestVariant ? bestVariant.id : null,
          matchedVariantText: bestVariant ? bestVariant.text : canonical,
          matchedWordCount: bestWordLen,
          matchedCharCount: bestCharLen
        });
      }
    }

    // Tri : meilleur score, puis variante la plus longue
    termMatches.sort((a, b) => {
      if (Math.abs(b.score - a.score) > 0.015) return b.score - a.score;
      if (b.matchedWordCount !== a.matchedWordCount) return b.matchedWordCount - a.matchedWordCount;
      return b.matchedCharCount - a.matchedCharCount;
    });

    const topPart = termMatches[0] || null;
    const partScore = topPart ? topPart.score : 0;

    // §4.3 Seuils de décision
    let decision = 'FAILED';
    if (partScore >= thresholdHigh) {
      decision = 'CONFIRMED';
    } else if (partScore >= thresholdMedium) {
      decision = 'AMBIGUOUS';
    }

    // Calcul des mots non reconnus pour l'enrichissement du lexique (§6.3)
    const matchedWords = new Set();
    if (topPart && partScore >= thresholdMedium && topPart.matchedVariantText) {
      normalizeVoiceText(topPart.matchedVariantText).split(' ').forEach(w => matchedWords.add(w));
    }
    if (bestVehicle.matchedText) {
      bestVehicle.matchedText.split(' ').forEach(w => matchedWords.add(w));
    }
    if (detectedYear) matchedWords.add(String(detectedYear));

    const unrecognizedTokens = noStopWords.filter(w =>
      w.length >= 3 &&
      !WOLOF_FILLERS.has(w) &&
      !matchedWords.has(w) &&
      !/^\d+$/.test(w)
    );

    return {
      normalizedTranscript: fullNorm,
      decision,
      confidence: partScore,
      thresholds: { high: thresholdHigh, medium: thresholdMedium },
      part: topPart && partScore >= thresholdMedium ? {
        id: topPart.id,
        code: topPart.code,
        categoryId: topPart.categoryId,
        label: topPart.label,
        score: topPart.score,
        matchedVariantId: topPart.matchedVariantId,
        matchedVariantText: topPart.matchedVariantText
      } : null,
      vehicle: {
        brand: bestVehicle.brand,
        model: bestVehicle.model,
        year: detectedYear,
        score: bestVehicle.score
      },
      alternatives: termMatches.slice(0, 3).map(m => ({
        id: m.id,
        code: m.code,
        label: m.label,
        score: m.score,
        categoryId: m.categoryId
      })),
      unrecognizedTokens
    };
  }

  // Mots génériques automobiles qui ne suffisent pas seuls à distinguer une pièce (ex: "frein" est dans plaquettes, disque, liquide...)
  const GENERIC_PART_HEADWORDS = new Set([
    'frein', 'freins', 'freinage', 'filtre', 'filtres', 'pompe', 'pompes', 'moteur', 'huile',
    'joint', 'joints', 'capteur', 'capteurs', 'cable', 'cables', 'courroie', 'courroies',
    'kit', 'bloc', 'support', 'boite', 'boitier', 'feu', 'feux', 'eau', 'air', 'clim',
    'climatisation', 'porte', 'roue', 'roues', 'direction', 'suspension', 'embrayage',
    'echappement', 'barre', 'bras', 'tube', 'tuyau', 'durite', 'liquide', 'gaz', 'gasoil',
    'essence', 'carburant', 'vitre', 'pare', 'choc', 'chocs', 'valve', 'vanne', 'bougie',
    'bougies', 'disque', 'disques', 'garniture', 'garnitures', 'butee', 'cylindre', 'arbre',
    'pneu', 'pneus', 'jante', 'jantes', 'contacteur', 'mecanisme', 'bouchon', 'reservoir'
  ]);

  // Identifie automatiquement le PartTerm du lexique Super Admin correspondant à un titre de pièce vendeur
  function matchProductToLexiconTerm(productText, lexiconTerms) {
    if (!productText || !Array.isArray(lexiconTerms) || lexiconTerms.length === 0) return null;
    const ext = extractVoiceCriteria(String(productText), lexiconTerms, [], {
      thresholdHigh: 0.80,
      thresholdMedium: 0.68
    });
    return ext && ext.part ? ext.part : null;
  }

  function singularizeToken(t) {
    if (!t || t.length < 5) return t;
    if (t.endsWith('aux') && t.length >= 6) return t.slice(0, -3) + 'al';
    if (t.endsWith('s') || t.endsWith('x')) return t.slice(0, -1);
    return t;
  }

  // Filtrage intelligent du catalogue produits à partir des critères vocaux + variantes du lexique Super Admin
  function filterCatalogByVoiceCriteria(products, extraction, lexiconTerms) {
    if (!Array.isArray(products) || !extraction) return [];
    const partLabel = extraction.part ? normalizeVoiceText(extraction.part.label) : '';
    const partNoStop = stripFrenchStopwords(partLabel);
    const partCode = extraction.part ? extraction.part.code : null;
    const partId = extraction.part ? extraction.part.id : null;
    const brand = extraction.vehicle && extraction.vehicle.brand ? normalizeVoiceText(extraction.vehicle.brand) : '';
    const model = extraction.vehicle && extraction.vehicle.model ? normalizeVoiceText(extraction.vehicle.model) : '';
    const year = extraction.vehicle && extraction.vehicle.year ? String(extraction.vehicle.year) : '';
    const hasVehicleConstraint = Boolean(brand || model || year);

    // 1. Construire les phrases exactes (nom canonique + toutes les variantes VALIDEE du lexique Super Admin)
    const exactPhrases = new Set();
    const distinctiveTokens = new Set();

    const registerPhrase = (txt) => {
      const norm = normalizeVoiceText(txt);
      const noStop = stripFrenchStopwords(norm);
      if (norm && norm.length >= 3) exactPhrases.add(norm);
      if (noStop && noStop.length >= 3) {
        exactPhrases.add(noStop);
        const words = noStop.split(' ').filter(Boolean);
        const singPhrase = words.map(singularizeToken).join(' ');
        if (singPhrase.length >= 3) exactPhrases.add(singPhrase);
        // Un mot isolé n'est considéré distinctif que s'il est long (>=4) et non générique
        if (words.length === 1) {
          const w = words[0];
          const ws = singularizeToken(w);
          if (w.length >= 4 && !GENERIC_PART_HEADWORDS.has(w) && !GENERIC_PART_HEADWORDS.has(ws)) {
            distinctiveTokens.add(w);
            distinctiveTokens.add(ws);
          }
        } else {
          words.forEach(w => {
            const ws = singularizeToken(w);
            if (w.length >= 6 && !GENERIC_PART_HEADWORDS.has(w) && !GENERIC_PART_HEADWORDS.has(ws)) {
              distinctiveTokens.add(w);
              distinctiveTokens.add(ws);
            }
          });
        }
      }
    };

    if (partLabel) registerPhrase(partLabel);
    if (extraction.part && extraction.part.matchedVariantText) registerPhrase(extraction.part.matchedVariantText);

    if (Array.isArray(lexiconTerms) && (partId || partCode)) {
      const termObj = lexiconTerms.find(t =>
        (partId && String(t.id) === String(partId)) ||
        (partCode && t.code === partCode)
      );
      if (termObj) {
        if (termObj.canonical_name || termObj.canonicalName) {
          registerPhrase(termObj.canonical_name || termObj.canonicalName);
        }
        if (Array.isArray(termObj.variants)) {
          termObj.variants.forEach(v => {
            if (!v.status || v.status === 'VALIDEE') registerPhrase(v.text);
          });
        }
      }
    }

    const phraseList = Array.from(exactPhrases);
    const distinctiveList = Array.from(distinctiveTokens);

    const scored = [];
    for (const p of products) {
      const pName = normalizeVoiceText(p.name || p.title || '');
      const pNameNoStop = stripFrenchStopwords(pName);
      const pNameSing = pNameNoStop.split(' ').filter(Boolean).map(singularizeToken).join(' ');
      const pOem = normalizeVoiceText(p.oem || '');
      const pVeh = normalizeVoiceText(`${p.vehicle || ''} ${p.compatibleCar || ''} ${p.compatible_car || ''} ${p.years || ''} ${(p.specs && p.specs.years) || ''} ${p.name || ''}`);
      const pFull = `${pName} ${pOem}`.trim();
      const pFullNoStop = `${pNameNoStop} ${pOem}`.trim();

      let partMatch = !partLabel;
      let directLexiconLink = false;

      if (partLabel) {
        const prodTermId = p.partTermId || p.part_term_id || null;
        const prodTermCode = p.partTermCode || p.part_term_code || null;

        // A. Lien direct par part_term_id / part_term_code du lexique Super Admin
        const directMatch =
          (partId && prodTermId && String(prodTermId) === String(partId)) ||
          (partCode && prodTermCode && String(prodTermCode) === String(partCode));

        // Si le produit est déjà rattaché à un AUTRE PartTerm explicite, ne pas le confondre
        const linkedToDifferentTerm =
          !directMatch &&
          ((partId && prodTermId && String(prodTermId) !== String(partId)) ||
           (partCode && prodTermCode && String(prodTermCode) !== String(partCode)));

        if (directMatch) {
          partMatch = true;
          directLexiconLink = true;
        } else if (!linkedToDifferentTerm) {
          // B. Correspondance par phrase complète de variante (FR ou Wolof) du lexique
          const phraseHit = phraseList.some(ph =>
            hasWholePhrase(pFull, ph) ||
            hasWholePhrase(pFullNoStop, ph) ||
            hasWholePhrase(pNameSing, ph)
          );

          if (phraseHit) {
            partMatch = true;
          } else {
            // C. Classification automatique du titre produit via le lexique complet (gère fautes & phonétique)
            const inferred = Array.isArray(lexiconTerms) && lexiconTerms.length > 0
              ? matchProductToLexiconTerm(p.name || p.title || '', lexiconTerms)
              : null;

            if (inferred) {
              partMatch = (partId && String(inferred.id) === String(partId)) ||
                          (partCode && inferred.code === partCode);
              if (partMatch) directLexiconLink = true;
            } else if (distinctiveList.length > 0) {
              // D. Fallback uniquement sur mots distinctifs non génériques
              partMatch = distinctiveList.some(tok =>
                pNameNoStop.includes(tok) || pNameSing.includes(tok)
              );
            } else {
              partMatch = pFull.includes(partNoStop || partLabel);
            }
          }
        }
      }

      if (!partMatch) continue;

      let vehicleMatch = true;
      let vehicleStrict = true;
      if (model || brand) {
        const hasModel = model ? (pVeh.includes(model) || (model.length >= 4 && levenshteinSimilarity(pVeh, model) >= 0.8)) : false;
        const hasBrand = brand ? pVeh.includes(brand) : false;
        vehicleMatch = hasModel || hasBrand;
        vehicleStrict = hasModel || (!model && hasBrand);
      }

      let yearMatch = true;
      if (year && pVeh) {
        if (pVeh.includes(year)) {
          yearMatch = true;
        } else {
          const yrNum = parseInt(year, 10);
          const m = pVeh.match(/(\d{4})\s*[-–/]\s*(\d{4})/);
          if (m) {
            yearMatch = yrNum >= parseInt(m[1], 10) && yrNum <= parseInt(m[2], 10);
          } else {
            yearMatch = !/\b(19\d\d|20\d\d)\b/.test(pVeh);
          }
        }
      }

      let rank = 1;
      let matchLevel = 'part_only';
      if (!hasVehicleConstraint) {
        rank = 3;
        matchLevel = 'exact';
      } else if (vehicleStrict && yearMatch) {
        rank = 3;
        matchLevel = 'exact';
      } else if (vehicleMatch) {
        rank = 2;
        matchLevel = 'part_vehicle';
      }

      scored.push({
        ...p,
        _voiceMatchLevel: matchLevel,
        _voiceRank: rank,
        _voiceDirectLexicon: directLexiconLink
      });
    }

    scored.sort((a, b) => {
      if (b._voiceRank !== a._voiceRank) return b._voiceRank - a._voiceRank;
      if (Boolean(b._voiceDirectLexicon) !== Boolean(a._voiceDirectLexicon)) return b._voiceDirectLexicon ? 1 : -1;
      return (Number(b.stock) || 0) - (Number(a.stock) || 0);
    });

    return scored;
  }

  return {
    normalizeVoiceText,
    stripFrenchStopwords,
    convertSpokenFrenchYears,
    frenchPhonex,
    levenshteinSimilarity,
    trigramSimilarity,
    extractVoiceCriteria,
    matchProductToLexiconTerm,
    filterCatalogByVoiceCriteria
  };
}));
