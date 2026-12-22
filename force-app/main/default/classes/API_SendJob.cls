/** A single bound send. No provider parameters are serialized into the job. */
public with sharing class API_SendJob implements Queueable, Database.AllowsCallouts {
    private String attemptKey;
    public API_SendJob(String key) {
        API_QuotaService.requireWorker();
        attemptKey = key;
    }
    public void execute(QueueableContext context) {
        API_DispatchRuntime.executeBound(attemptKey,context);
    }
}
