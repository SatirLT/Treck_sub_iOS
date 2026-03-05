# TreckSubscriptions

iOS subscription management SDK — полная замена Apphud.
Обрабатывает подписки через **StoreKit 2** напрямую, трекает аналитику и шлёт всё на **ваш сервер**.

## Архитектура

```
iOS App
   │
   ├── TreckSubscriptions (SDK entry point)
   │       │
   │       ├── StoreKitManager      — StoreKit 2: продукты, покупки, статус подписок
   │       ├── AnalyticsTracker     — трекинг событий + EventQueue (офлайн буфер)
   │       ├── ReceiptValidator     — валидация JWS/чека через ваш сервер
   │       ├── APIClient            — HTTP клиент → ваш бэкенд
   │       └── SubscriptionDashboardView — SwiftUI дашборд
   │
   └── Your Server
           │
           ├── /subscriptions/events    ← события аналитики
           ├── /subscriptions/validate  ← валидация чека/JWS
           └── /subscriptions/dashboard ← данные для дашборда
                   │
                   └── Your Tracker (Amplitude, Mixpanel, AppsFlyer, etc.)
```

## Установка

### Swift Package Manager

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/SatirLT/Treck_sub_iOS", from: "1.0.0")
]
```

Или через Xcode: **File → Add Package Dependencies** → вставить URL репозитория.

## Быстрый старт

### 1. Инициализация (AppDelegate / App init)

```swift
import TreckSubscriptions

@main
struct MyApp: App {
    init() {
        TreckSubscriptions.configure(
            productIDs: [
                "com.myapp.subscription.weekly",
                "com.myapp.subscription.monthly",
                "com.myapp.subscription.annual"
            ],
            serverConfig: TreckServerConfig(
                baseURL: URL(string: "https://api.yourserver.com")!,
                apiKey: "YOUR_API_KEY"
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(TreckSubscriptions.shared)
        }
    }
}
```

### 2. Покупка подписки

```swift
let result = try await TreckSubscriptions.shared.purchase(productID: "com.myapp.subscription.monthly")

switch result {
case .purchased(let info):
    print("✅ Куплено! Истекает: \(info?.expirationDate ?? Date())")
case .cancelled:
    print("Пользователь отменил")
case .pending:
    print("Ожидает подтверждения (Family Sharing)")
case .unknown:
    break
}
```

### 3. Проверка статуса

```swift
@EnvironmentObject var subscriptions: TreckSubscriptions

if subscriptions.isSubscribed {
    // Показать премиум контент
}

if let info = subscriptions.activeSubscription {
    print("Продукт: \(info.id)")
    print("До конца: \(info.daysUntilExpiration ?? 0) дней")
    print("Триал: \(info.isInTrialPeriod)")
}
```

### 4. Установить User ID (после логина)

```swift
TreckSubscriptions.shared.setUserID("user_12345")
```

### 5. Дашборд

```swift
// В любом View:
SubscriptionDashboardView(
    apiClient: TreckSubscriptions.shared.apiClient,
    storeKitManager: TreckSubscriptions.shared.storeKit,
    analyticsTracker: TreckSubscriptions.shared.analytics
)
```

---

## Аналитические события

Все события автоматически трекаются и шлются на ваш сервер:

| Событие | Когда |
|---------|-------|
| `subscription_started` | Новая подписка |
| `trial_started` | Начало бесплатного триала |
| `subscription_renewed` | Автоматическое продление |
| `subscription_cancelled` | Отключение автопродления |
| `subscription_expired` | Истечение подписки |
| `subscription_revoked` | Возврат / отзыв Apple |
| `subscription_restored` | Восстановление покупок |
| `billing_issue` | Проблема с оплатой |
| `grace_period_started` | Начало льготного периода |
| `paywall_shown` | Показ пейвола |
| `paywall_dismissed` | Закрытие пейвола |
| `purchase_failed` | Ошибка покупки |

### Структура события (JSON → ваш сервер)

```json
{
  "events": [{
    "event": {
      "id": "uuid",
      "type": "subscription_started",
      "timestamp": "2024-01-15T10:30:00Z",
      "session_id": "...",
      "user_id": "user_123",
      "device_id": "...",
      "app_version": "2.1.0",
      "os_version": "17.2",
      "platform": "iOS",
      "environment": "production",
      "properties": {
        "product_id": "com.app.monthly",
        "original_transaction_id": "123456789",
        "transaction_id": "987654321",
        "price": 9.99,
        "currency_code": "USD",
        "localized_price": "$9.99",
        "is_trial_period": false,
        "purchase_date": "2024-01-15T10:30:00Z",
        "expiration_date": "2024-02-15T10:30:00Z"
      }
    },
    "jws": "eyJ...",
    "app_bundle_id": "com.myapp.ios"
  }],
  "batch_id": "uuid",
  "sent_at": "2024-01-15T10:30:05Z"
}
```

---

## Серверная часть

Ваш сервер должен реализовать следующие эндпоинты:

### `POST /subscriptions/events`

Принимает батч событий. Ответ: `{"success": true}`.
Далее пересылает в ваш трекер (Amplitude, Mixpanel, AppsFlyer, Firebase и т.д.)

### `POST /subscriptions/validate`

Валидация JWS транзакции через [App Store Server API](https://developer.apple.com/documentation/appstoreserverapi).

```json
// Request
{ "jws": "eyJ...", "product_id": "com.app.monthly" }

// Response
{
  "is_valid": true,
  "product_id": "com.app.monthly",
  "expires_date": "2024-02-15T10:30:00Z",
  "is_trial_period": false,
  "original_transaction_id": "123456789",
  "environment": "Production"
}
```

### `GET /subscriptions/dashboard/stats`

Возвращает агрегированную статистику для дашборда (MRR, ARR, churn, конверсия и т.д.)

### `GET /subscriptions/dashboard/events?limit=50`

Список последних событий для отображения в дашборде.

---

## Конфигурация

```swift
TreckServerConfig(
    baseURL: URL(string: "https://api.yourserver.com")!,
    apiKey: "YOUR_SECRET_KEY",
    eventsEndpoint: "/subscriptions/events",       // default
    validateEndpoint: "/subscriptions/validate",   // default
    maxBatchSize: 50,       // events per batch
    retryCount: 3,          // retries on network failure
    timeoutInterval: 30     // seconds
)

AnalyticsTracker.Config(
    flushInterval: 15,      // seconds between auto-flushes
    batchSize: 20,          // events per request
    debugLogging: true      // print to console
)
```

---

## Что заменяет из Apphud

| Apphud | TreckSubscriptions |
|--------|--------------------|
| `Apphud.start(apiKey:)` | `TreckSubscriptions.configure(...)` |
| `Apphud.purchase(product)` | `TreckSubscriptions.shared.purchase(productID:)` |
| `Apphud.hasActiveSubscription()` | `TreckSubscriptions.shared.isSubscribed` |
| `Apphud.subscription()` | `TreckSubscriptions.shared.activeSubscription` |
| `Apphud.restorePurchases()` | `TreckSubscriptions.shared.restorePurchases()` |
| Apphud webhooks | `APIClient` → ваш сервер |
| Apphud analytics | `AnalyticsTracker` → ваш сервер → трекер |
| Apphud dashboard | `SubscriptionDashboardView` |

---

## Требования

- iOS 16.0+
- Swift 5.9+
- StoreKit 2 (встроен в iOS 15+)

## Лицензия

MIT
