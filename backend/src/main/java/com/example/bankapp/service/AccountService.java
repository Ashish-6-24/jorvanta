package com.example.bankapp.service;

import com.example.bankapp.model.Account;
import com.example.bankapp.model.Transaction;
import com.example.bankapp.repository.AccountRepository;
import com.example.bankapp.repository.TransactionRepository;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Objects;

@Service
public class AccountService implements UserDetailsService {

    private final AccountRepository accountRepository;
    private final TransactionRepository transactionRepository;
    private final PasswordEncoder passwordEncoder;

    public AccountService(AccountRepository accountRepository,
                          TransactionRepository transactionRepository,
                          PasswordEncoder passwordEncoder) {
        this.accountRepository = accountRepository;
        this.transactionRepository = transactionRepository;
        this.passwordEncoder = passwordEncoder;
    }

    @Override
    public Account loadUserByUsername(String username) throws UsernameNotFoundException {
        return accountRepository.findByUsername(username)
                .orElseThrow(() -> new UsernameNotFoundException("User not found: " + username));
    }

    public boolean registerAccount(String username, String password) {
        if (username == null || username.trim().isEmpty()
                || password == null || password.length() < 4
                || username.trim().length() > 100) {
            return false;
        }
        String normalizedUsername = username.trim();
        if (accountRepository.findByUsername(normalizedUsername).isPresent()) {
            return false;
        }
        Account account = new Account(normalizedUsername, passwordEncoder.encode(password));
        accountRepository.save(account);
        return true;
    }

    @Transactional
    public void deposit(Account account, BigDecimal amount) {
        validateAmount(amount);
        Account lockedAccount = findLockedAccount(account.getUsername());
        lockedAccount.setBalance(lockedAccount.getBalance().add(amount));
        accountRepository.save(lockedAccount);

        Transaction transaction = new Transaction(amount, "Deposit", LocalDateTime.now(), lockedAccount);
        transactionRepository.save(transaction);
    }

    @Transactional
    public boolean withdraw(Account account, BigDecimal amount) {
        validateAmount(amount);
        Account lockedAccount = findLockedAccount(account.getUsername());
        if (lockedAccount.getBalance().compareTo(amount) < 0) {
            return false;
        }
        lockedAccount.setBalance(lockedAccount.getBalance().subtract(amount));
        accountRepository.save(lockedAccount);

        Transaction transaction = new Transaction(amount, "Withdrawal", LocalDateTime.now(), lockedAccount);
        transactionRepository.save(transaction);
        return true;
    }

    @Transactional
    public String transferAmount(Account from, String toUsername, BigDecimal amount) {
        validateAmount(amount);
        String recipientName = toUsername == null ? "" : toUsername.trim();
        if (recipientName.isEmpty()) {
            return "Recipient not found.";
        }
        if (from.getUsername().equals(recipientName)) {
            return "Cannot transfer to yourself.";
        }

        Account senderRecord = accountRepository.findByUsername(from.getUsername()).orElse(null);
        Account recipientRecord = accountRepository.findByUsername(recipientName).orElse(null);
        if (senderRecord == null) {
            throw new UsernameNotFoundException("User not found: " + from.getUsername());
        }
        if (recipientRecord == null) {
            return "Recipient not found.";
        }
        if (senderRecord.getBalance().compareTo(amount) < 0) {
            return "Insufficient funds.";
        }

        Account first;
        Account second;
        if (senderRecord.getId() <= recipientRecord.getId()) {
            first = accountRepository.findWithLockById(senderRecord.getId()).orElseThrow();
            second = accountRepository.findWithLockById(recipientRecord.getId()).orElseThrow();
        } else {
            first = accountRepository.findWithLockById(recipientRecord.getId()).orElseThrow();
            second = accountRepository.findWithLockById(senderRecord.getId()).orElseThrow();
        }
        Account sender = senderRecord.getId().equals(first.getId()) ? first : second;
        Account to = recipientRecord.getId().equals(first.getId()) ? first : second;

        if (sender.getBalance().compareTo(amount) < 0) {
            return "Insufficient funds.";
        }

        sender.setBalance(sender.getBalance().subtract(amount));
        to.setBalance(to.getBalance().add(amount));
        accountRepository.save(sender);
        accountRepository.save(to);

        LocalDateTime now = LocalDateTime.now();
        transactionRepository.save(new Transaction(amount, "Transfer Out", now, sender));
        transactionRepository.save(new Transaction(amount, "Transfer In", now, to));

        return null; // null means success
    }

    public List<Transaction> getTransactionHistory(Account account) {
        return transactionRepository.findByAccountIdOrderByTimestampDesc(account.getId());
    }

    private Account findLockedAccount(String username) {
        return accountRepository.findWithLockByUsername(Objects.requireNonNull(username, "username"))
                .orElseThrow(() -> new UsernameNotFoundException("User not found: " + username));
    }

    private void validateAmount(BigDecimal amount) {
        if (amount == null
                || amount.compareTo(BigDecimal.ZERO) <= 0
                || amount.scale() > 2
                || amount.precision() > 17) {
            throw new IllegalArgumentException("Enter a positive amount with no more than two decimal places.");
        }
    }
}
