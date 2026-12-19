trigger UserLibraryTrigger on User_Library__c (before insert, before update) {
    NexusPersonalHandler.prepare(Trigger.new, Trigger.oldMap);
}
