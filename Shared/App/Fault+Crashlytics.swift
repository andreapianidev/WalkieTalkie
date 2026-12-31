//creato da Andrea Piani - 31/12/26 - https://www.andreapiani.com - Fault+Crashlytics.swift
//  Talky (iOS e Mac)

import FirebaseCrashlytics
import Foundation
import os.log
#if os(iOS)
import FirebaseAnalytics
#endif

extension Fault {
    /// Errore non fatale in Crashlytics, che raggruppa per dominio e codice: il dominio e' il guasto.
    /// Sull'iPhone anche un evento, per contarli. Il Mac non ha statistiche.
    nonisolated func record(detail: String, code: Int) {
        os_log("%{public}@: %{public}@", type: .error, rawValue, detail)
        #if !DEBUG
        #if os(iOS)
        Analytics.logEvent(rawValue, parameters: ["detail": String(detail.prefix(100))])
        #endif
        Crashlytics.crashlytics().record(error: NSError(domain: rawValue, code: code,
                                                        userInfo: [NSLocalizedDescriptionKey: detail]))
        #endif
    }
}
