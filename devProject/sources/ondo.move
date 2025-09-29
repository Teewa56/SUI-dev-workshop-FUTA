module dev_workshop::ondo {
    use std::signer;
    use std::address;
    use std::error;

    /// Errors
    const E_NOT_ADMIN: u64 = 1;
    const E_VAULT_EXISTS: u64 = 2;
    const E_VAULT_MISSING: u64 = 3;
    const E_INSUFFICIENT_BALANCE: u64 = 4;
    const E_ALREADY_INITIALIZED: u64 = 5;

    /// Admin marker stored under the admin's account (the deployer / controller).
    resource struct Admin {
        owner: address
    }

    /// Tracks total supply (stored under the admin's account).
    resource struct Supply {
        total: u64
    }

    /// Each user who wants Ondo should have a Vault resource at their account address.
    resource struct Vault {
        balance: u64
    }

    /// Initialize the module: must be called once by the admin (typically the package owner).
    /// Publishes Admin and Supply under the admin signer.
    public entry fun init(admin: &signer) acquires Admin, Supply {
        let admin_addr = signer::address_of(admin);
        // Prevent double init for same address
        if (exists<Admin>(admin_addr)) {
            abort E_ALREADY_INITIALIZED;
        }
        move_to<Admin>(admin, Admin { owner: admin_addr });
        move_to<Supply>(admin, Supply { total: 0 });
    }

    /// Create a Vault for the caller. Each account should call this once before receiving Ondo.
    public entry fun create_vault(account: &signer) acquires Vault {
        let addr = signer::address_of(account);
        if (exists<Vault>(addr)) {
            abort E_VAULT_EXISTS;
        }
        move_to<Vault>(account, Vault { balance: 0 });
    }

    /// Admin-only: mint tokens to a recipient's vault.
    /// Note: recipient must already have a vault (call create_vault).
    public entry fun mint_to(admin: &signer, recipient: address, amount: u64) acquires Admin, Supply, Vault {
        assert!(is_admin(admin), E_NOT_ADMIN);

        // Update total supply (stored under admin)
        let admin_addr = signer::address_of(admin);
        let s_ref = borrow_global_mut<Supply>(admin_addr);
        s_ref.total = s_ref.total + amount;

        // Credit recipient
        if (!exists<Vault>(recipient)) {
            // cannot create vault under an address we don't control; require recipient to create their vault
            abort E_VAULT_MISSING;
        }
        let r_ref = borrow_global_mut<Vault>(recipient);
        r_ref.balance = r_ref.balance + amount;
    }

    /// Transfer Ondo from the caller to another account's vault.
    /// Both parties must have Vaults.
    public entry fun transfer(sender: &signer, recipient: address, amount: u64) acquires Vault {
        let s_addr = signer::address_of(sender);

        if (!exists<Vault>(s_addr) || !exists<Vault>(recipient)) {
            abort E_VAULT_MISSING;
        }

        let s_ref = borrow_global_mut<Vault>(s_addr);
        if (s_ref.balance < amount) {
            abort E_INSUFFICIENT_BALANCE;
        }
        s_ref.balance = s_ref.balance - amount;

        let r_ref = borrow_global_mut<Vault>(recipient);
        r_ref.balance = r_ref.balance + amount;
    }

    /// Admin-only: burn tokens from a holder's vault, reducing total supply.
    /// Holder must have a vault and enough balance.
    public entry fun burn_from(admin: &signer, holder: address, amount: u64) acquires Admin, Supply, Vault {
        assert!(is_admin(admin), E_NOT_ADMIN);

        if (!exists<Vault>(holder)) {
            abort E_VAULT_MISSING;
        }
        let h_ref = borrow_global_mut<Vault>(holder);
        if (h_ref.balance < amount) {
            abort E_INSUFFICIENT_BALANCE;
        }
        h_ref.balance = h_ref.balance - amount;

        let admin_addr = signer::address_of(admin);
        let s_ref = borrow_global_mut<Supply>(admin_addr);
        // assume caller ensures amount <= s_ref.total
        s_ref.total = s_ref.total - amount;
    }

    /// View balance of an address. Returns 0 if no vault exists.
    public fun balance_of(account: address): u64 acquires Vault {
        if (!exists<Vault>(account)) {
            return 0;
        }
        let v = borrow_global<Vault>(account);
        v.balance
    }

    /// View total supply (requires the admin address where Supply is stored).
    public fun total_supply(admin_addr: address): u64 acquires Supply {
        if (!exists<Supply>(admin_addr)) {
            return 0;
        }
        let s_ref = borrow_global<Supply>(admin_addr);
        s_ref.total
    }

    /// Helper: check if signer is the admin (owner).
    fun is_admin(s: &signer): bool acquires Admin {
        let addr = signer::address_of(s);
        exists<Admin>(addr)
    }

}