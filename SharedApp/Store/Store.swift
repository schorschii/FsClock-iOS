//
//  Store.swift
//  fsclock
//
//  In-app purchase handling (StoreKit 2). Equivalent of FeatureCheck.java:
//  a one-time purchase unlocks the settings on all devices of the Apple Account.
//

import Foundation
import StoreKit
import Combine

@MainActor
final class Store: ObservableObject {

    static let shared = Store()
    static let unlockSettingsProductId = "systems.sieber.fsclock.settings"

    private static let unlockApiUrl = URL(string: "https://apps.sieber.systems/activate")!
    private static let unlockFeature = "systems.sieber.fsclock.settings"
    private static let unlockedByCodeKey = "unlocked-settings-by-code"

    @Published private(set) var product: Product?
    @Published private(set) var unlockedSettings: Bool
    @Published private(set) var isPurchasing = false
    @Published var errorMessage: String?

    private var updatesTask: Task<Void, Never>?

    private init() {
        // cached value: available immediately and offline
        unlockedSettings = ClockSettings.load().purchasedSettings
    }

    /// Call once on app launch.
    func start() {
        guard updatesTask == nil else { return }
        // purchases made on other devices, Ask to Buy approvals, refunds, ...
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(result)
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        for await result in Transaction.currentEntitlements {
            await handle(result)
        }
        if product == nil {
            do {
                product = try await Product.products(for: [Self.unlockSettingsProductId]).first
            } catch {
                product = nil
            }
        }
    }

    func purchaseUnlockSettings() async {
        guard let product else {
            errorMessage = String(localized: "Could not fetch current prices for in-app purchases.")
            return
        }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                await handle(verification)
            case .pending, .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restorePurchases() async {
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
        await refresh()
    }

    private func handle(_ result: VerificationResult<Transaction>) async {
        // only trust transactions signed by the App Store
        guard case .verified(let transaction) = result,
              transaction.productID == Self.unlockSettingsProductId else { return }
        setUnlocked(transaction.revocationDate == nil)
        await transaction.finish()
    }

    /// Checks an unlock code with the activation server and unlocks the settings if it is valid.
    /// Throws an error with a user-presentable message otherwise.
    func redeemUnlockCode(_ code: String) async throws {
        var request = URLRequest(url: Self.unlockApiUrl)
        request.httpMethod = "GET"
        request.setValue(Self.unlockFeature, forHTTPHeaderField: "X-Unlock-Feature")
        request.setValue(code.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "X-Unlock-Code")
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let response: URLResponse
        do {
            (_, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw UnlockError(message: String(localized: "Please check your internet connection and try again."))
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        // the activation server answers a valid code with the (non-standard) status 999
        guard status == 999 else {
            throw UnlockError(message: String(localized: "Invalid code (\(status))"))
        }
        ClockSettings.defaults.set(true, forKey: Self.unlockedByCodeKey)
        setUnlocked(true)
    }

    struct UnlockError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private func setUnlocked(_ unlocked: Bool) {
        // a refunded purchase must not lock settings that were unlocked with a code
        let value = unlocked || ClockSettings.defaults.bool(forKey: Self.unlockedByCodeKey)
        unlockedSettings = value
        ClockSettings.setPurchasedSettings(value)
    }
}
