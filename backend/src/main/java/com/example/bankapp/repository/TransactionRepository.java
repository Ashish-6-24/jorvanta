package com.example.bankapp.repository;

import com.example.bankapp.model.Transaction;
import java.util.List;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

/** Data access for ledger transactions supporting paginated views and recent context queries. */
public interface TransactionRepository extends JpaRepository<Transaction, Long> {

  /** One page of an account history sorted per Pageable. */
  Page<Transaction> findByAccountId(Long accountId, Pageable pageable);

  /** The 5 newest transactions for dashboard recent activity and AI assistant context. */
  List<Transaction> findTop5ByAccountIdOrderByTimestampDescIdDesc(Long accountId);
}
