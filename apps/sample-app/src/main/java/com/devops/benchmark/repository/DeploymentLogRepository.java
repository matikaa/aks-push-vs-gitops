package com.devops.benchmark.repository;

import com.devops.benchmark.model.DeploymentLog;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface DeploymentLogRepository extends JpaRepository<DeploymentLog, Long> {
    List<DeploymentLog> findTop10ByOrderByRecordedAtDesc();
}
