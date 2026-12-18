package com.example.bankapp.service;

import java.util.ArrayDeque;
import java.util.Deque;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.LongSupplier;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Component;

/**
 * Per-user guard for the AI chat: permits at most one request in flight and MAX_PER_WINDOW requests
 * per minute so slow CPU inference cannot be monopolized by one user.
 */
@Component
public class ChatRateLimiter {

  /** Outcome of attempting to acquire a chat slot for a user. */
  public enum Result {
    OK,
    BUSY,
    TOO_MANY
  }

  private static final int MAX_PER_WINDOW = 10;
  private static final long WINDOW_MS = 60_000;
  private static final int EVICT_THRESHOLD = 256;

  private static final class UserState {
    final Deque<Long> recent = new ArrayDeque<>();
    boolean busy;
  }

  private final Map<String, UserState> states = new ConcurrentHashMap<>();
  private final LongSupplier clock;

  /** Constructs a rate limiter backed by the system wall clock. */
  @Autowired
  public ChatRateLimiter() {
    this(System::currentTimeMillis);
  }

  ChatRateLimiter(LongSupplier clock) {
    this.clock = clock;
  }

  /** Attempts to reserve an in-flight slot within the per-minute quota for username. */
  public Result tryAcquire(String username) {
    long now = clock.getAsLong();
    if (states.size() > EVICT_THRESHOLD) {
      evictExpired(now);
    }
    Result[] result = new Result[1];
    states.compute(
        username,
        (key, existing) -> {
          UserState state = existing != null ? existing : new UserState();
          prune(state, now);
          if (state.busy) {
            result[0] = Result.BUSY;
            return state;
          }
          if (state.recent.size() >= MAX_PER_WINDOW) {
            result[0] = Result.TOO_MANY;
            return state;
          }
          state.busy = true;
          state.recent.addLast(now);
          result[0] = Result.OK;
          return state;
        });
    return result[0];
  }

  /** Releases the active in-flight flag once the chat call finishes. */
  public void release(String username) {
    long now = clock.getAsLong();
    states.computeIfPresent(
        username,
        (key, state) -> {
          state.busy = false;
          prune(state, now);
          return state.recent.isEmpty() ? null : state;
        });
  }

  int activeEntryCount() {
    return states.size();
  }

  private void evictExpired(long now) {
    for (String user : states.keySet()) {
      states.computeIfPresent(
          user,
          (key, state) -> {
            prune(state, now);
            return (!state.busy && state.recent.isEmpty()) ? null : state;
          });
    }
  }

  private static void prune(UserState state, long now) {
    while (!state.recent.isEmpty() && now - state.recent.peekFirst() > WINDOW_MS) {
      state.recent.pollFirst();
    }
  }
}
