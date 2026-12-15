package com.example.bankapp.repository;

import com.example.bankapp.model.Account;
import jakarta.persistence.LockModeType;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

/** Data access for customer accounts with case-insensitive lookup and row-level write locking. */
public interface AccountRepository extends JpaRepository<Account, Long> {

  Optional<Account> findByUsername(String username);

  /** Case-insensitive lookup so "Alice" and "alice" refer to the same user. */
  Optional<Account> findByUsernameIgnoreCase(String username);

  /** Acquires a row write lock so concurrent balance updates do not overwrite each other. */
  @Lock(LockModeType.PESSIMISTIC_WRITE)
  @Query("select a from Account a where a.id = :id")
  Optional<Account> findByIdForUpdate(@Param("id") Long id);
}
