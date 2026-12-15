package com.example.bankapp.service;

import static org.junit.jupiter.api.Assertions.assertEquals;

import java.util.concurrent.atomic.AtomicLong;
import org.junit.jupiter.api.Test;

class ChatRateLimiterTest {

  @Test
  void allowsOneInFlightRequestPerUser() {
    ChatRateLimiter limiter = new ChatRateLimiter();
    assertEquals(ChatRateLimiter.Result.OK, limiter.tryAcquire("alice"));
    assertEquals(ChatRateLimiter.Result.BUSY, limiter.tryAcquire("alice"));
    limiter.release("alice");
    assertEquals(ChatRateLimiter.Result.OK, limiter.tryAcquire("alice"));
  }

  @Test
  void limitsUserToTenRequestsPerMinute() {
    ChatRateLimiter limiter = new ChatRateLimiter();
    for (int i = 0; i < 10; i++) {
      assertEquals(ChatRateLimiter.Result.OK, limiter.tryAcquire("alice"));
      limiter.release("alice");
    }
    assertEquals(ChatRateLimiter.Result.TOO_MANY, limiter.tryAcquire("alice"));
  }

  @Test
  void tracksLimitsSeparatelyForEachUser() {
    ChatRateLimiter limiter = new ChatRateLimiter();
    assertEquals(ChatRateLimiter.Result.OK, limiter.tryAcquire("alice"));
    assertEquals(ChatRateLimiter.Result.OK, limiter.tryAcquire("bob"));
  }

  @Test
  void evictsIdleUsersOnceWindowExpires() {
    AtomicLong now = new AtomicLong(1_000_000L);
    ChatRateLimiter limiter = new ChatRateLimiter(now::get);
    for (int i = 0; i < 300; i++) {
      String user = "user-" + i;
      assertEquals(ChatRateLimiter.Result.OK, limiter.tryAcquire(user));
      limiter.release(user);
    }
    now.addAndGet(61_000L);
    assertEquals(ChatRateLimiter.Result.OK, limiter.tryAcquire("fresh-user"));
    limiter.release("fresh-user");
    assertEquals(1, limiter.activeEntryCount());
  }
}
