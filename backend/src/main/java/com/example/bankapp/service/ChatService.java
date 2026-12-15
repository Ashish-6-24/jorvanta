package com.example.bankapp.service;

import com.example.bankapp.model.Account;
import com.example.bankapp.model.Transaction;
import java.util.List;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestTemplate;

/** Banking AI assistant backed by an Ollama chat endpoint. */
@Service
public class ChatService {

  private static final Logger log = LoggerFactory.getLogger(ChatService.class);

  private static final String SYSTEM_PROMPT =
      "You are the banking assistant for JORVANTA. "
          + "Reply directly to the customer in 1 to 2 natural conversational sentences using plain "
          + "prose only. Never repeat or copy the account summary back, never output bullet lists "
          + "or numbered steps, and never invent numbers or balances. "
          + "You cannot move money; direct customers to the Deposit, Withdraw, and Transfer "
          + "forms under Move money on the dashboard.";

  private static final String DEMO_CONTEXT =
      "Account summary for alice (ID 3): current balance is $125.50. "
          + "Recent activity from newest to oldest: Deposit of $50.00 on 2026-12-10; "
          + "Withdrawal of $24.50 on 2026-12-09.";

  @Value("${ollama.url}")
  private String ollamaUrl;

  @Value("${ollama.model}")
  private String model;

  private final RestTemplate restTemplate;
  private final AccountService accountService;

  /** Creates a ChatService with bounded Ollama HTTP connect and read timeouts. */
  @Autowired
  public ChatService(
      AccountService accountService,
      @Value("${ollama.connect-timeout-ms:5000}") int connectTimeoutMs,
      @Value("${ollama.read-timeout-ms:120000}") int readTimeoutMs) {
    this(accountService, buildRestTemplate(connectTimeoutMs, readTimeoutMs));
  }

  ChatService(AccountService accountService, RestTemplate restTemplate) {
    this.accountService = accountService;
    this.restTemplate = restTemplate;
  }

  private static RestTemplate buildRestTemplate(int connectTimeoutMs, int readTimeoutMs) {
    SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
    factory.setConnectTimeout(connectTimeoutMs);
    factory.setReadTimeout(readTimeoutMs);
    return new RestTemplate(factory);
  }

  /** Answers a customer prompt using fresh account balance and recent ledger context. */
  public String chat(Account sessionAccount, String userMessage) {
    if (userMessage == null || userMessage.isBlank()) {
      return "Please enter a message.";
    }
    Account account = accountService.getFreshAccount(sessionAccount);
    List<Transaction> recent = accountService.getRecentTransactions(account);
    String userContent = buildContext(account, recent) + "\n\nCustomer asks: " + userMessage.trim();

    Map<String, Object> request =
        Map.of(
            "model",
            model,
            "messages",
            List.of(
                Map.of("role", "system", "content", SYSTEM_PROMPT),
                Map.of(
                    "role",
                    "user",
                    "content",
                    DEMO_CONTEXT + "\n\nCustomer asks: what is my balance?"),
                Map.of(
                    "role", "assistant", "content", "Hi alice! Your current balance is $125.50."),
                Map.of(
                    "role",
                    "user",
                    "content",
                    DEMO_CONTEXT + "\n\nCustomer asks: what was my recent transaction?"),
                Map.of(
                    "role",
                    "assistant",
                    "content",
                    "Your most recent transaction was a deposit of $50.00 on 2026-12-10."),
                Map.of(
                    "role",
                    "user",
                    "content",
                    DEMO_CONTEXT + "\n\nCustomer asks: how do I transfer money?"),
                Map.of(
                    "role",
                    "assistant",
                    "content",
                    "You can send funds anytime using the Transfer form under Move money on your "
                        + "dashboard."),
                Map.of("role", "user", "content", userContent)),
            "stream",
            false,
            "options",
            Map.of("temperature", 0.2, "num_predict", 120));

    try {
      Map<?, ?> response = restTemplate.postForObject(ollamaUrl + "/api/chat", request, Map.class);
      if (response != null && response.get("message") instanceof Map<?, ?> message) {
        Object content = message.get("content");
        if (content != null && !content.toString().isBlank()) {
          return content.toString().trim();
        }
      }
      return "Sorry, I couldn't process that.";
    } catch (HttpClientErrorException.NotFound e) {
      log.error(
          "Ollama model '{}' not found at {}: {}", model, ollamaUrl, e.getResponseBodyAsString());
      return "The AI model '" + model + "' is not installed. Run: ollama pull " + model;
    } catch (ResourceAccessException e) {
      log.error("Could not reach Ollama at {}: {}", ollamaUrl, e.getMessage());
      return "AI assistant is unavailable or took too long to respond. "
          + "Please make sure Ollama is running and try again.";
    } catch (Exception e) {
      log.error("Ollama chat request failed", e);
      return "AI assistant ran into an error. Please try again.";
    }
  }

  private String buildContext(Account account, List<Transaction> transactions) {
    StringBuilder sb = new StringBuilder();
    sb.append("Account summary for ")
        .append(account.getUsername())
        .append(" (ID ")
        .append(account.getId())
        .append("): current balance is $")
        .append(account.getBalance())
        .append(". ");

    if (!transactions.isEmpty()) {
      sb.append("Recent activity from newest to oldest: ");
      int limit = Math.min(transactions.size(), 5);
      for (int i = 0; i < limit; i++) {
        Transaction t = transactions.get(i);
        if (i > 0) {
          sb.append("; ");
        }
        sb.append(t.getType())
            .append(" of $")
            .append(t.getAmount())
            .append(" on ")
            .append(t.getTimestamp().toLocalDate());
      }
      sb.append(".");
    } else {
      sb.append("No transactions yet.");
    }

    return sb.toString();
  }
}
