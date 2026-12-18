package com.example.bankapp.controller;

import com.example.bankapp.model.Account;
import com.example.bankapp.model.Transaction;
import com.example.bankapp.service.AccountService;
import java.math.BigDecimal;
import org.springframework.data.domain.Page;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

/** MVC controller for registration, login, dashboard operations, and paginated ledger history. */
@Controller
public class BankController {

  private final AccountService accountService;

  public BankController(AccountService accountService) {
    this.accountService = accountService;
  }

  @GetMapping("/")
  public String home() {
    return "redirect:/dashboard";
  }

  @GetMapping("/login")
  public String loginPage() {
    return "login";
  }

  @GetMapping("/register")
  public String registerPage() {
    return "register";
  }

  /** Registers a new user account or re-renders registration with validation feedback. */
  @PostMapping("/register")
  public String register(
      @RequestParam(defaultValue = "") String username,
      @RequestParam(defaultValue = "") String password,
      Model model) {
    String safeUsername = username == null ? "" : username.trim();
    String error = accountService.registerAccount(safeUsername, password);
    if (error == null) {
      return "redirect:/login?registered";
    }
    model.addAttribute("error", error);
    model.addAttribute("enteredUsername", safeUsername);
    return "register";
  }

  /** Renders the dashboard with fresh DB balance and up to 5 recent transactions. */
  @GetMapping("/dashboard")
  public String dashboard(@AuthenticationPrincipal Account account, Model model) {
    Account currentAccount = accountService.getFreshAccount(account);
    model.addAttribute("account", currentAccount);
    model.addAttribute("recentTransactions", accountService.getRecentTransactions(currentAccount));
    return "dashboard";
  }

  /** Deposits funds into the authenticated user account. */
  @PostMapping("/deposit")
  public String deposit(
      @AuthenticationPrincipal Account account,
      @RequestParam BigDecimal amount,
      RedirectAttributes redirectAttributes) {
    String error = accountService.deposit(account, amount);
    if (error != null) {
      redirectAttributes.addFlashAttribute("error", error);
    }
    return "redirect:/dashboard";
  }

  /** Withdraws funds from the authenticated user account. */
  @PostMapping("/withdraw")
  public String withdraw(
      @AuthenticationPrincipal Account account,
      @RequestParam BigDecimal amount,
      RedirectAttributes redirectAttributes) {
    String error = accountService.withdraw(account, amount);
    if (error != null) {
      redirectAttributes.addFlashAttribute("error", error);
    }
    return "redirect:/dashboard";
  }

  /** Transfers funds from the authenticated user account to a named recipient. */
  @PostMapping("/transfer")
  public String transfer(
      @AuthenticationPrincipal Account account,
      @RequestParam String toUsername,
      @RequestParam BigDecimal amount,
      RedirectAttributes redirectAttributes) {
    String error = accountService.transferAmount(account, toUsername, amount);
    if (error != null) {
      redirectAttributes.addFlashAttribute("error", error);
    }
    return "redirect:/dashboard";
  }

  /** Renders paginated transaction history, newest first. */
  @GetMapping("/transactions")
  public String transactions(
      @AuthenticationPrincipal Account account,
      @RequestParam(defaultValue = "0") int page,
      Model model) {
    Account currentAccount = accountService.getFreshAccount(account);
    Page<Transaction> result = accountService.getTransactionPage(currentAccount, page);
    model.addAttribute("account", currentAccount);
    model.addAttribute("transactions", result.getContent());
    model.addAttribute("currentPage", result.getNumber());
    model.addAttribute("totalPages", result.getTotalPages());
    model.addAttribute("totalElements", result.getTotalElements());
    return "transactions";
  }
}
