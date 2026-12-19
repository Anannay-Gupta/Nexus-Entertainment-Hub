trigger NexusProfileTrigger on Nexus_Profile__c (before insert, before update) {
    NexusPersonalHandler.prepare(Trigger.new, Trigger.oldMap);
}
