#!/usr/bin/env python3
"""I quattro prodotti di Talky su Google Play: listino di iPhone, piu' basso nei paesi a reddito medio e basso.

    uv run --with 'pyjwt[crypto]' --with pycountry scripts/play_prodotti.py          mostra i prezzi
    uv run --with 'pyjwt[crypto]' --with pycountry scripts/play_prodotti.py --scrivi  crea o aggiorna e attiva

`prezzi_ios.json` e' il listino letto da App Store Connect; l'annuale e' rimasto a 9,99 anche dopo che iPhone e' passato
a 19,99 per i nuovi (27/12/2026). `prezzi_mercato.json` lo supera nei 92 paesi dove quel prezzo e' fuori mercato, con gli
importi che Etere usa gia' li'. Brasile e Turchia restano sul listino di iPhone: li' si vende. Dove Google Play vende nella stessa valuta il
prezzo e' identico; dove Apple vende in dollari e Google nella valuta del posto, e' lo stesso valore cambiato.
La chiave dell'account di servizio sta fuori dal repository: PLAY_SERVICE_ACCOUNT oppure il percorso qui sotto.
"""
import json, math, os, re, sys, time, urllib.error, urllib.parse, urllib.request
from pathlib import Path

import jwt
import pycountry

HERE = Path(__file__).resolve().parent
RES = HERE.parent / "app/src/main/res"
ROOT = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.immaginet.talky.android"
KEY = json.loads(Path(os.environ.get("PLAY_SERVICE_ACCOUNT", Path.home() / "google-play-mcp/secrets/service-account.json")).read_text())
LANGUAGES = {"en-US": "values", "ar": "values-ar", "de-DE": "values-de", "es-ES": "values-es", "fr-FR": "values-fr",
             "id": "values-in", "it-IT": "values-it", "ja-JP": "values-ja", "ko-KR": "values-ko", "ms": "values-ms",
             "pl-PL": "values-pl", "pt-BR": "values-pt-rBR", "ru-RU": "values-ru", "th": "values-th", "tr-TR": "values-tr",
             "vi": "values-vi", "zh-CN": "values-zh-rCN", "zh-TW": "values-zh-rTW"}


def token():
    now = int(time.time())
    claim = jwt.encode({"iss": KEY["client_email"], "scope": "https://www.googleapis.com/auth/androidpublisher",
                        "aud": KEY["token_uri"], "iat": now, "exp": now + 3600}, KEY["private_key"], algorithm="RS256")
    body = urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer", "assertion": claim}).encode()
    return json.load(urllib.request.urlopen(KEY["token_uri"], body))["access_token"]


def call(method, path, body=None):
    request = urllib.request.Request(ROOT + path, json.dumps(body).encode() if body is not None else None,
                                     {"Authorization": "Bearer " + TOKEN, "Content-Type": "application/json"}, method=method)
    try:
        return json.loads(urllib.request.urlopen(request, timeout=90).read() or b"{}")
    except urllib.error.HTTPError as error:
        sys.exit(f"{method} {path}: {error.code} {error.read().decode()[:1500]}")


def money(amount, currency):
    units = math.floor(amount + 1e-9)
    return {"currencyCode": currency, "units": str(units), "nanos": round((amount - units) * 100) * 10_000_000}


def value(m):
    return int(m.get("units", 0)) + m.get("nanos", 0) / 1e9


def tidy(amount, sample):
    """Un prezzo tondo, con i centesimi solo dove Google li usa in quella valuta."""
    if sample.get("nanos"):
        return max(0.99, round(amount + 0.01) - 0.01)
    step = 10 ** max(0, math.floor(math.log10(amount)) - 1)
    return max(step, round(amount / step) * step)


def price_list(apple, market):
    converted = {}

    def convert(amount, currency):
        if (amount, currency) not in converted:
            converted[amount, currency] = call("POST", "/pricing:convertRegionPrices", {"price": money(amount, currency)})
        return converted[amount, currency]

    usa = float(apple["USA"][0])
    base = convert(usa, "USD")
    prices = {}
    for region, google in base["convertedRegionPrices"].items():
        currency = google["price"]["currencyCode"]
        country = pycountry.countries.get(alpha_2=region)
        amount, sold_in = apple.get(country.alpha_3 if country else "", (usa, "USD"))
        amount = float(amount)
        if sold_in == currency:
            prices[region] = money(amount, currency)
        else:
            # Il cambio di Google aggiunge l'IVA; quello di Apple e' gia' il prezzo finale.
            here = convert(amount, sold_in)["convertedRegionPrices"][region]
            prices[region] = money(tidy(value(here["price"]) - value(here["taxAmount"]), here["price"]), currency)
    for region, (amount, currency) in market.items():
        if prices[region]["currencyCode"] != currency:
            sys.exit(f"{region}: Google vende in {prices[region]['currencyCode']}, prezzi_mercato.json dice {currency}")
        prices[region] = money(amount, currency)
    other = {"usdPrice": money(usa, "USD"), "eurPrice": money(float(apple["IRL"][0]), "EUR")}
    return prices, other, base["regionVersion"]["version"]


def texts(folder):
    found = dict(re.findall(r'<string name="(\w+)">(.*?)</string>', (RES / folder / "strings_ios.xml").read_text()))
    clean = lambda key: found[key].strip('"').replace("\\'", "'").replace('\\"', '"').replace("&amp;", "&")
    pro, all_of = "Talky Pro", clean("ios_paywall_subtitle")
    return {"weekly": (f"{pro}: {clean('ios_paywall_plan_weekly')}", all_of),
            "annual": (f"{pro}: {clean('ios_paywall_plan_yearly')}", all_of),
            "lifetime": (f"{pro}: {clean('ios_paywall_plan_lifetime')}", clean("ios_paywall_plan_lifetime_detail")),
            "themes": (clean("ios_themes_pack_title"), clean("ios_themes_pack_subtitle"))}


def listings(plan):
    return [{"languageCode": code, "title": words[plan][0], "description": words[plan][1]}
            for code, words in ((code, texts(folder)) for code, folder in LANGUAGES.items())]


def subscription(plan, product, period, prices, other, version):
    body = {
        "packageName": "com.immaginet.talky.android", "productId": product, "listings": listings(plan),
        "basePlans": [{
            "basePlanId": plan,
            "autoRenewingBasePlanType": {
                "billingPeriodDuration": period, "gracePeriodDuration": "P3D" if plan == "weekly" else "P14D",
                "resubscribeState": "RESUBSCRIBE_STATE_ACTIVE", "legacyCompatible": True,
                "prorationMode": "SUBSCRIPTION_PRORATION_MODE_CHARGE_FULL_PRICE_IMMEDIATELY"
            },
            "regionalConfigs": [{"regionCode": r, "newSubscriberAvailability": True, "price": p} for r, p in prices.items()],
            "otherRegionsConfig": {**other, "newSubscriberAvailability": True}
        }]
    }
    query = urllib.parse.urlencode({"regionsVersion.version": version, "updateMask": "listings,basePlans", "allowMissing": "true"})
    call("PATCH", f"/subscriptions/{product}?{query}", body)
    call("POST", f"/subscriptions/{product}/basePlans/{plan}:activate", {})


def one_time(plan, product, prices, other, version):
    body = {
        "packageName": "com.immaginet.talky.android", "productId": product, "listings": listings(plan),
        "purchaseOptions": [{
            "purchaseOptionId": "buy", "buyOption": {"legacyCompatible": True},
            "regionalPricingAndAvailabilityConfigs": [{"regionCode": r, "price": p, "availability": "AVAILABLE"} for r, p in prices.items()],
            "newRegionsConfig": {**other, "availability": "AVAILABLE"}
        }]
    }
    query = urllib.parse.urlencode({"regionsVersion.version": version, "updateMask": "listings,purchaseOptions", "allowMissing": "true"})
    call("PATCH", f"/onetimeproducts/{product}?{query}", body)
    call("POST", f"/oneTimeProducts/{product}/purchaseOptions:batchUpdateStates", {"requests": [
        {"activatePurchaseOptionRequest": {"packageName": "com.immaginet.talky.android", "productId": product, "purchaseOptionId": "buy"}}]})


TOKEN = token()
MARKET = json.loads((HERE / "prezzi_mercato.json").read_text())
PRODUCTS = {"weekly": ("talky_pro_weekly", "P1W"), "annual": ("talky_pro_annual", "P1Y"),
            "lifetime": ("talky_pro_lifetime", None), "themes": ("talky_themes_allpack", None)}
for plan, apple in json.loads((HERE / "prezzi_ios.json").read_text()).items():
    product, period = PRODUCTS[plan]
    prices, other, version = price_list(apple, MARKET[plan])
    same = sum(1 for r, p in prices.items() if (c := pycountry.countries.get(alpha_2=r)) and apple.get(c.alpha_3, (0, ""))[1] == p["currencyCode"])
    print(product, len(prices), "paesi,", same, "nella valuta di iPhone,", len(MARKET[plan]), "di mercato:",
          {r: f"{value(prices[r]):g} {prices[r]['currencyCode']}" for r in ("IT", "US", "GB", "IN", "BR", "JP", "TR", "AR", "UA", "NG", "MA") if r in prices})
    if "--scrivi" in sys.argv:
        if period:
            subscription(plan, product, period, prices, other, version)
        else:
            one_time(plan, product, prices, other, version)
        print("  scritto e attivato")
