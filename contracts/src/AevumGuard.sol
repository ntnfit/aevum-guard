// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ITUSD8} from "./ITUSD8.sol";

/// @title AevumGuard
/// @notice Scoped AI Agent Treasury & Gasless tUSD8 Invoice Clearinghouse on QDay Aevum (Chain ID 44005).
///         Enforces per-transaction spend caps, rolling 24-hour daily budgets, session expiration,
///         Confirmation-of-Payee allowlists, and instant human kill-switch revocation on-chain.
contract AevumGuard {
    // -------------------------------------------------------------------------
    // Errors
    // -------------------------------------------------------------------------
    error ZeroAddress();
    error ZeroAmount();
    error InvalidPolicyParams();
    error Reentrancy();
    error TokenTransferFailed();
    error InsufficientVaultBalance(uint256 available, uint256 required);
    error AgentNotActive(address owner, address agent);
    error SessionExpired(uint64 expiresAt, uint64 currentTime);
    error ExceedsPerTxCap(uint256 amount, uint256 maxPerTx);
    error ExceedsDailyLimit(uint256 attempted, uint256 remaining);
    error PayeeNotAllowlisted(address owner, address agent, address payee);
    error InvoiceNotFound(uint256 invoiceId);
    error InvoiceNotOpen(uint256 invoiceId);
    error InvoiceExpired(uint256 invoiceId, uint64 dueAt);
    error UnauthorizedCaller();

    // -------------------------------------------------------------------------
    // Types
    // -------------------------------------------------------------------------
    enum InvoiceStatus {
        Open,
        Paid,
        Cancelled
    }

    struct AgentPolicy {
        bool active;
        bool requireAllowlist;
        uint64 expiresAt;
        uint64 windowStart;
        uint128 maxPerTx;
        uint128 dailyLimit;
        uint128 spentInWindow;
        string label;
    }

    struct Invoice {
        uint256 id;
        address creator;
        address payee;
        uint128 amount;
        uint64 createdAt;
        uint64 dueAt;
        InvoiceStatus status;
        address paidByOwner;
        address settledByAgent;
        string memo;
    }

    // -------------------------------------------------------------------------
    // Storage
    // -------------------------------------------------------------------------
    ITUSD8 public immutable token;
    uint256 public nextInvoiceId = 1;
    uint256 public totalVolumeSettled;
    uint256 public totalInvoicesPaid;

    mapping(address => uint256) public vaultBalance;
    mapping(address => mapping(address => AgentPolicy)) private _policies;
    mapping(address => mapping(address => mapping(address => bool))) public payeeAllowlist;
    mapping(uint256 => Invoice) private _invoices;

    uint256 private _locked = 1;

    // -------------------------------------------------------------------------
    // Events
    // -------------------------------------------------------------------------
    event VaultDeposited(address indexed owner, uint256 amount, bool gaslessEIP3009);
    event VaultWithdrawn(address indexed owner, address indexed to, uint256 amount);
    event AgentPolicyGranted(
        address indexed owner,
        address indexed agent,
        uint128 maxPerTx,
        uint128 dailyLimit,
        uint64 expiresAt,
        bool requireAllowlist,
        string label
    );
    event AgentRevoked(address indexed owner, address indexed agent);
    event PayeeAllowlistUpdated(
        address indexed owner,
        address indexed agent,
        address indexed payee,
        bool allowed
    );
    event InvoiceCreated(
        uint256 indexed invoiceId,
        address indexed creator,
        address indexed payee,
        uint128 amount,
        uint64 dueAt,
        string memo
    );
    event InvoiceCancelled(uint256 indexed invoiceId, address indexed creator);
    event InvoicePaid(
        uint256 indexed invoiceId,
        address indexed owner,
        address indexed agent,
        address payee,
        uint128 amount,
        string memo
    );

    // -------------------------------------------------------------------------
    // Modifiers
    // -------------------------------------------------------------------------
    modifier nonReentrant() {
        if (_locked != 1) revert Reentrancy();
        _locked = 2;
        _;
        _locked = 1;
    }

    // -------------------------------------------------------------------------
    // Constructor
    // -------------------------------------------------------------------------
    constructor(address tUSD8Address) {
        if (tUSD8Address == address(0)) revert ZeroAddress();
        token = ITUSD8(tUSD8Address);
    }

    // -------------------------------------------------------------------------
    // Treasury Vault Deposits & Withdrawals
    // -------------------------------------------------------------------------

    /// @notice Standard ERC-20 deposit into caller's treasury vault (requires prior approve).
    function deposit(uint256 amount) external nonReentrant {
        if (amount == 0) revert ZeroAmount();
        vaultBalance[msg.sender] += amount;
        bool ok = token.transferFrom(msg.sender, address(this), amount);
        if (!ok) revert TokenTransferFailed();
        emit VaultDeposited(msg.sender, amount, false);
    }

    /// @notice Gasless EIP-3009 deposit into `owner`'s treasury vault.
    ///         Any relayer or agent can submit the signed authorization; funds credit `owner`.
    function depositWithAuthorization(
        address owner,
        uint256 amount,
        uint256 validAfter,
        uint256 validBefore,
        bytes32 nonce,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external nonReentrant {
        if (owner == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();

        vaultBalance[owner] += amount;
        token.transferWithAuthorization(
            owner,
            address(this),
            amount,
            validAfter,
            validBefore,
            nonce,
            v,
            r,
            s
        );
        emit VaultDeposited(owner, amount, true);
    }

    /// @notice Human owner withdraws idle tUSD8 from their vault at any time.
    function withdraw(address to, uint256 amount) external nonReentrant {
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        uint256 bal = vaultBalance[msg.sender];
        if (bal < amount) revert InsufficientVaultBalance(bal, amount);

        vaultBalance[msg.sender] = bal - amount;
        bool ok = token.transfer(to, amount);
        if (!ok) revert TokenTransferFailed();
        emit VaultWithdrawn(msg.sender, to, amount);
    }

    // -------------------------------------------------------------------------
    // Scoped AI Agent Policy Management
    // -------------------------------------------------------------------------

    /// @notice Grant or update a least-privilege session policy for an autonomous AI agent.
    function grantAgentPolicy(
        address agent,
        uint128 maxPerTx,
        uint128 dailyLimit,
        uint64 expiresAt,
        bool requireAllowlist,
        string calldata label
    ) external {
        if (agent == address(0)) revert ZeroAddress();
        if (maxPerTx == 0 || dailyLimit == 0 || maxPerTx > dailyLimit) {
            revert InvalidPolicyParams();
        }
        if (expiresAt <= uint64(block.timestamp)) {
            revert InvalidPolicyParams();
        }

        AgentPolicy storage p = _policies[msg.sender][agent];
        p.active = true;
        p.requireAllowlist = requireAllowlist;
        p.expiresAt = expiresAt;
        p.maxPerTx = maxPerTx;
        p.dailyLimit = dailyLimit;
        p.label = label;
        if (p.windowStart == 0 || block.timestamp >= uint256(p.windowStart) + 1 days) {
            p.windowStart = uint64(block.timestamp);
            p.spentInWindow = 0;
        }

        emit AgentPolicyGranted(
            msg.sender,
            agent,
            maxPerTx,
            dailyLimit,
            expiresAt,
            requireAllowlist,
            label
        );
    }

    /// @notice Instant kill-switch: immediately revokes an AI agent's spending permission.
    function revokeAgent(address agent) external {
        _policies[msg.sender][agent].active = false;
        emit AgentRevoked(msg.sender, agent);
    }

    /// @notice Confirmation-of-Payee: allow or remove a verified vendor address for an agent.
    function setPayeeAllowed(address agent, address payee, bool allowed) external {
        if (agent == address(0) || payee == address(0)) revert ZeroAddress();
        payeeAllowlist[msg.sender][agent][payee] = allowed;
        emit PayeeAllowlistUpdated(msg.sender, agent, payee, allowed);
    }

    // -------------------------------------------------------------------------
    // Invoice Registry & Agentic Settlement
    // -------------------------------------------------------------------------

    /// @notice Register an on-chain tUSD8 payable invoice.
    function createInvoice(
        address payee,
        uint128 amount,
        uint64 dueAt,
        string calldata memo
    ) external returns (uint256 invoiceId) {
        if (payee == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (dueAt != 0 && dueAt <= uint64(block.timestamp)) revert InvalidPolicyParams();

        invoiceId = nextInvoiceId++;
        _invoices[invoiceId] = Invoice({
            id: invoiceId,
            creator: msg.sender,
            payee: payee,
            amount: amount,
            createdAt: uint64(block.timestamp),
            dueAt: dueAt,
            status: InvoiceStatus.Open,
            paidByOwner: address(0),
            settledByAgent: address(0),
            memo: memo
        });

        emit InvoiceCreated(invoiceId, msg.sender, payee, amount, dueAt, memo);
    }

    /// @notice Creator cancels an unpaid invoice.
    function cancelInvoice(uint256 invoiceId) external {
        Invoice storage inv = _invoices[invoiceId];
        if (inv.id == 0) revert InvoiceNotFound(invoiceId);
        if (inv.creator != msg.sender) revert UnauthorizedCaller();
        if (inv.status != InvoiceStatus.Open) revert InvoiceNotOpen(invoiceId);

        inv.status = InvoiceStatus.Cancelled;
        emit InvoiceCancelled(invoiceId, msg.sender);
    }

    /// @notice Autonomous AI agent settles an open invoice from `owner`'s vault within strict guardrails.
    function payInvoiceAsAgent(address owner, uint256 invoiceId) external nonReentrant {
        Invoice storage inv = _invoices[invoiceId];
        if (inv.id == 0) revert InvoiceNotFound(invoiceId);
        if (inv.status != InvoiceStatus.Open) revert InvoiceNotOpen(invoiceId);
        if (inv.dueAt != 0 && block.timestamp > inv.dueAt) {
            revert InvoiceExpired(invoiceId, inv.dueAt);
        }

        AgentPolicy storage p = _policies[owner][msg.sender];
        if (!p.active) revert AgentNotActive(owner, msg.sender);
        if (block.timestamp > p.expiresAt) {
            revert SessionExpired(p.expiresAt, uint64(block.timestamp));
        }
        if (p.requireAllowlist && !payeeAllowlist[owner][msg.sender][inv.payee]) {
            revert PayeeNotAllowlisted(owner, msg.sender, inv.payee);
        }
        if (inv.amount > p.maxPerTx) {
            revert ExceedsPerTxCap(inv.amount, p.maxPerTx);
        }

        // Rolling 24-hour budget window
        if (block.timestamp >= uint256(p.windowStart) + 1 days) {
            p.windowStart = uint64(block.timestamp);
            p.spentInWindow = 0;
        }
        uint256 remaining = uint256(p.dailyLimit) - uint256(p.spentInWindow);
        if (inv.amount > remaining) {
            revert ExceedsDailyLimit(inv.amount, remaining);
        }

        uint256 bal = vaultBalance[owner];
        if (bal < inv.amount) {
            revert InsufficientVaultBalance(bal, inv.amount);
        }

        // Effects before interaction
        p.spentInWindow += inv.amount;
        vaultBalance[owner] = bal - inv.amount;
        inv.status = InvoiceStatus.Paid;
        inv.paidByOwner = owner;
        inv.settledByAgent = msg.sender;
        totalVolumeSettled += inv.amount;
        totalInvoicesPaid += 1;

        bool ok = token.transfer(inv.payee, inv.amount);
        if (!ok) revert TokenTransferFailed();

        emit InvoicePaid(invoiceId, owner, msg.sender, inv.payee, inv.amount, inv.memo);
    }

    /// @notice Human owner settles an open invoice directly from their vault.
    function payInvoiceDirect(uint256 invoiceId) external nonReentrant {
        Invoice storage inv = _invoices[invoiceId];
        if (inv.id == 0) revert InvoiceNotFound(invoiceId);
        if (inv.status != InvoiceStatus.Open) revert InvoiceNotOpen(invoiceId);
        if (inv.dueAt != 0 && block.timestamp > inv.dueAt) {
            revert InvoiceExpired(invoiceId, inv.dueAt);
        }

        uint256 bal = vaultBalance[msg.sender];
        if (bal < inv.amount) {
            revert InsufficientVaultBalance(bal, inv.amount);
        }

        vaultBalance[msg.sender] = bal - inv.amount;
        inv.status = InvoiceStatus.Paid;
        inv.paidByOwner = msg.sender;
        inv.settledByAgent = address(0);
        totalVolumeSettled += inv.amount;
        totalInvoicesPaid += 1;

        bool ok = token.transfer(inv.payee, inv.amount);
        if (!ok) revert TokenTransferFailed();

        emit InvoicePaid(invoiceId, msg.sender, address(0), inv.payee, inv.amount, inv.memo);
    }

    // -------------------------------------------------------------------------
    // Read-Only View Helpers
    // -------------------------------------------------------------------------

    function getPolicy(address owner, address agent) external view returns (AgentPolicy memory) {
        return _policies[owner][agent];
    }

    function getRemainingDailyAllowance(address owner, address agent) external view returns (uint256) {
        AgentPolicy memory p = _policies[owner][agent];
        if (!p.active || block.timestamp > p.expiresAt) return 0;
        if (block.timestamp >= uint256(p.windowStart) + 1 days) {
            return p.dailyLimit;
        }
        return uint256(p.dailyLimit) - uint256(p.spentInWindow);
    }

    function getInvoice(uint256 invoiceId) external view returns (Invoice memory) {
        return _invoices[invoiceId];
    }
}
