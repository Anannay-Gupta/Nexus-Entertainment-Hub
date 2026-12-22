trigger NexusDispatchSubscriber on Nexus_Dispatch__e (after insert) {
    API_DispatchRuntime.receive(Trigger.new);
}
