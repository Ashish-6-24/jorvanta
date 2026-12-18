package com.example.bankapp.service;

import com.example.bankapp.model.Account;
import com.example.bankapp.model.Transaction;
import com.example.bankapp.repository.AccountRepository;
import com.example.bankapp.repository.TransactionRepository;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.List;
import java.util.regex.Pattern;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Core banking operations: registration, deposits, withdrawals, transfers, and ledger queries. */
@Service
public class AccountService implements UserDetailsService {

  public static final int TRANSACTIONS_PAGE_SIZE = 10;
  private static final Pattern USERNAME_PATTERN = Pattern.compile("^[a-z0-9._-]{3,30}$");
  private static final BigDecimal MAX_AMOUNT = new BigDecimal("99999999999999999.99");
  private static final String INVALID_AMOUNT = "Please enter a valid amount greater than zero.";

  private final AccountRepository accountRepository;
  private final TransactionRepository transactionRepository;
  private final PasswordEncoder passwordEncoder;

  /** Constructs the account service with repositories and password encoder. */
  public AccountService(
      AccountRepository accountRepository,
      TransactionRepository transactionRepository,
      PasswordEncoder passwordEncoder) {
    this.accountRepository = accountRepository;
    this.transactionRepository = transactionRepository;
    this.passwordEncoder = passwordEncoder;
  }

  @Override
  public Account loadUserByUsername(String username) throws UsernameNotFoundException {
    return accountRepository
        .findByUsernameIgnoreCase(username == null ? "" : username.trim())
        .orElseThrow(() -> new UsernameNotFoundException("User not found: " + username));
  }

  /** Returns null on success, otherwise an error message explaining validation failure. */
  public String registerAccount(String rawUsername, String password) {
    String username = rawUsername == null ? "" : rawUsername.trim().toLowerCase();
    if (username.isEmpty()) {
      return "Username is required.";
    }
    if (!USERNAME_PATTERN.matcher(username).matches()) {
      return "Username must be 3-30 characters: letters, numbers, dot, underscore or hyphen.";
    }
    if (password == null || password.isBlank()) {
      return "Password is required.";
    }
    if (password.length() < 4) {
      return "Password must be at least 4 characters.";
    }
    if (password.length() > 72) {
      return "Password must be at most 72 characters.";
    }
    if (accountRepository.findByUsernameIgnoreCase(username).isPresent()) {
      return "Username already taken. Please choose another.";
    }
    try {
      accountRepository.save(new Account(username, passwordEncoder.encode(password)));
    } catch (DataIntegrityViolationException e) {
      return "Username already taken. Please choose another.";
    }
    return null;
  }

  /** Reads fresh database state rather than the login-time session snapshot. */
  @Transactional(readOnly = true)
  public Account getFreshAccount(Account sessionAccount) {
    return accountRepository
        .findById(sessionAccount.getId())
        .orElseThrow(
            () -> new UsernameNotFoundException("User not found: " + sessionAccount.getUsername()));
  }

  /** Credits the account balance and records a Deposit ledger entry; returns null on success. */
  @Transactional
  public String deposit(Account sessionAccount, BigDecimal rawAmount) {
    BigDecimal amount = normalize(rawAmount);
    if (amount == null) {
      return INVALID_AMOUNT;
    }
    Account account = lock(sessionAccount.getId());
    account.setBalance(account.getBalance().add(amount));
    accountRepository.save(account);

    transactionRepository.save(
        new Transaction(amount, "Deposit", LocalDateTime.now(ZoneId.systemDefault()), account));
    return null;
  }

  /** Debits the account balance if sufficient funds exist; returns null on success. */
  @Transactional
  public String withdraw(Account sessionAccount, BigDecimal rawAmount) {
    BigDecimal amount = normalize(rawAmount);
    if (amount == null) {
      return INVALID_AMOUNT;
    }
    Account account = lock(sessionAccount.getId());
    if (account.getBalance().compareTo(amount) < 0) {
      return "Insufficient funds.";
    }
    account.setBalance(account.getBalance().subtract(amount));
    accountRepository.save(account);

    transactionRepository.save(
        new Transaction(amount, "Withdrawal", LocalDateTime.now(ZoneId.systemDefault()), account));
    return null;
  }

  /** Transfers funds using ascending ID lock ordering to prevent deadlocks; null on success. */
  @Transactional
  public String transferAmount(Account sessionFrom, String toUsername, BigDecimal rawAmount) {
    BigDecimal amount = normalize(rawAmount);
    if (amount == null) {
      return INVALID_AMOUNT;
    }
    if (toUsername == null || toUsername.isBlank()) {
      return "Recipient username is required.";
    }
    String recipient = toUsername.trim();
    if (sessionFrom.getUsername().equalsIgnoreCase(recipient)) {
      return "Cannot transfer to yourself.";
    }
    Account toLookup = accountRepository.findByUsernameIgnoreCase(recipient).orElse(null);
    if (toLookup == null) {
      return "Recipient not found.";
    }

    Long fromId = sessionFrom.getId();
    Long toId = toLookup.getId();
    Account from;
    Account to;
    if (fromId < toId) {
      from = lock(fromId);
      to = lock(toId);
    } else {
      to = lock(toId);
      from = lock(fromId);
    }

    if (from.getBalance().compareTo(amount) < 0) {
      return "Insufficient funds.";
    }

    from.setBalance(from.getBalance().subtract(amount));
    to.setBalance(to.getBalance().add(amount));
    accountRepository.save(from);
    accountRepository.save(to);

    LocalDateTime now = LocalDateTime.now();
    transactionRepository.save(new Transaction(amount, "Transfer Out", now, from));
    transactionRepository.save(new Transaction(amount, "Transfer In", now, to));

    return null;
  }

  /** Returns one page of newest-first transactions, clamping out-of-range page numbers. */
  @Transactional(readOnly = true)
  public Page<Transaction> getTransactionPage(Account account, int page) {
    Sort newestFirst =
        Sort.by(Sort.Direction.DESC, "timestamp").and(Sort.by(Sort.Direction.DESC, "id"));
    int safePage = Math.max(page, 0);
    Page<Transaction> result =
        transactionRepository.findByAccountId(
            account.getId(), PageRequest.of(safePage, TRANSACTIONS_PAGE_SIZE, newestFirst));
    if (result.getTotalPages() > 0 && safePage >= result.getTotalPages()) {
      result =
          transactionRepository.findByAccountId(
              account.getId(),
              PageRequest.of(result.getTotalPages() - 1, TRANSACTIONS_PAGE_SIZE, newestFirst));
    }
    return result;
  }

  /** Returns up to 5 newest transactions for the dashboard overview and AI assistant. */
  @Transactional(readOnly = true)
  public List<Transaction> getRecentTransactions(Account account) {
    return transactionRepository.findTop5ByAccountIdOrderByTimestampDescIdDesc(account.getId());
  }

  private Account lock(Long id) {
    return accountRepository
        .findByIdForUpdate(id)
        .orElseThrow(() -> new IllegalStateException("Account not found: " + id));
  }

  private BigDecimal normalize(BigDecimal amount) {
    if (amount == null) {
      return null;
    }
    BigDecimal rounded = amount.setScale(2, RoundingMode.HALF_UP);
    if (rounded.signum() <= 0 || rounded.compareTo(MAX_AMOUNT) > 0) {
      return null;
    }
    return rounded;
  }
}
